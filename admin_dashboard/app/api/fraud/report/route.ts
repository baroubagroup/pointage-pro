import { NextRequest, NextResponse } from 'next/server';
import crypto from 'crypto';
import { createClient } from '@/lib/supabase/server';
import { getManagerFcmTopic, sendFcmTopicNotification } from '@/lib/firebase-fcm';

export const dynamic = 'force-dynamic';

const RISK_POINTS: Record<string, { points: number; label: string }> = {
  MOCK_GPS_DETECTED: { points: 60, label: 'Faux GPS (Mock Location) détecté' },
  FAKE_GPS_APP_INSTALLED: { points: 70, label: 'Application Fake GPS / Spoofer détectée sur le téléphone' },
  ROOT_HOOK_DETECTED: { points: 80, label: 'Téléphone rooté ou module Magisk/LSPosed/Frida détecté' },
  EMULATOR_DETECTED: { points: 70, label: 'Émulateur Android détecté (appareil non physique)' },
  GPS_NETWORK_DIVERGENCE: { points: 65, label: 'Divergence majeure entre puce GPS et antennes réseau' },
  GNSS_SPOOF_ANOMALY: { points: 60, label: 'Signal GNSS synthétique figé détecté (0 satellite)' },
  TELEPORT_SPEED_ANOMALY: { points: 65, label: 'Téléportation GPS impossible détectée' },
  MULTI_ACCOUNT_DEVICE_ATTEMPT: { points: 50, label: 'Tentative multi-comptes sur téléphone verrouillé' },
  FACE_DUPLICATE_ATTEMPT: { points: 55, label: 'Tentative d\'enrôlement d\'un visage déjà lié à un autre compte' },
  FACE_MISMATCH_PUNCH: { points: 55, label: 'Échec vérification faciale directe au pointage (suspicion usurpation)' },
  FACE_MISMATCH_ASSISTED: { points: 35, label: 'Échec vérification Face ID (assistance collègue)' },
  LATE_CHECKOUT_SUSPICION: { points: 35, label: 'Départ anormalement tardif (> +30 min après fin prévue)' },
  OUT_OF_GEOFENCE_ATTEMPT: { points: 20, label: 'Tentative de pointage hors périmètre GPS' },
  WIFI_BSSID_MISMATCH: { points: 25, label: 'Wi-Fi entreprise requis non détecté' },
};

function evaluateFraudTier(totalScore: number, occurrences: number): 'LOW' | 'MODERATE' | 'CRITICAL' {
  if (totalScore >= 80 || occurrences >= 3) return 'CRITICAL';
  if (totalScore >= 40 || occurrences === 2) return 'MODERATE';
  return 'LOW';
}

export async function POST(req: NextRequest) {
  try {
    const body = await req.json();
    const orgId = typeof body.org_id === 'string' ? body.org_id.trim() : '';
    const orgCode = typeof body.org_code === 'string' ? body.org_code.trim() : null;
    const employeeId = typeof body.employee_id === 'string' ? body.employee_id.trim() : '';
    const employeeName = typeof body.employee_name === 'string' ? body.employee_name.trim() : 'Collaborateur';
    const reasonCode = typeof body.reason_code === 'string' ? body.reason_code.trim().toUpperCase() : 'UNKNOWN_ANOMALY';
    const deviceId = typeof body.device_id === 'string' ? body.device_id.trim() : '';
    const extra = body.details && typeof body.details === 'object' ? body.details : {};

    if (!orgId || !employeeId) {
      return NextResponse.json(
        { success: false, error: 'org_id et employee_id sont obligatoires.' },
        { status: 400 }
      );
    }

    const riskDef = RISK_POINTS[reasonCode] || { points: 20, label: reasonCode };
    const spooferPkgs = Array.isArray(extra.spoofer_packages)
      ? extra.spoofer_packages.map((x: any) => String(x)).filter(Boolean)
      : Array.isArray(extra.installed_mock_apps)
        ? extra.installed_mock_apps.map((x: any) => String(x)).filter(Boolean)
        : [];
    const rootReasons = Array.isArray(extra.reasons)
      ? extra.reasons.map((x: any) => String(x)).filter(Boolean)
      : [];
    const suffix =
      spooferPkgs.length > 0
        ? ` [${spooferPkgs.slice(0, 2).join(', ')}]`
        : rootReasons.length > 0
          ? ` [${rootReasons.slice(0, 2).join(', ')}]`
          : '';
    const enrichedLabel = `${riskDef.label}${suffix}`;
    const supabase = await createClient();

    // Calcul du barème sur les 30 derniers jours pour cet employé
    const sinceIso = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000).toISOString();
    const { data: recentEvents } = await supabase
      .from('pointage_audit_logs')
      .select('id, details, created_at, entry_hash')
      .eq('org_id', orgId)
      .eq('event_type', 'FRAUD_SUSPICION')
      .gte('created_at', sinceIso)
      .order('created_at', { ascending: false })
      .limit(200);

    const empEvents = (recentEvents || []).filter(
      (ev: any) => ev?.details?.employee_id === employeeId
    );
    const prevScore = empEvents.reduce(
      (sum: number, ev: any) => sum + (Number(ev?.details?.score_delta) || 0),
      0
    );
    const occurrences = empEvents.length + 1;
    const totalScore = prevScore + riskDef.points;
    const tier = evaluateFraudTier(totalScore, occurrences);

    const severity: 'INFO' | 'WARNING' | 'CRITICAL' =
      tier === 'CRITICAL' ? 'CRITICAL' : tier === 'MODERATE' ? 'WARNING' : 'INFO';

    // Récupérer dernier hash de la chaîne d'audit pour sceller l'entrée
    const { data: latestRow } = await supabase
      .from('pointage_audit_logs')
      .select('entry_hash')
      .order('created_at', { ascending: false })
      .limit(1)
      .maybeSingle();

    const prevHash = latestRow?.entry_hash || 'GENESIS';
    const createdAt = new Date().toISOString();
    const ipAddress = req.headers.get('x-forwarded-for')?.split(',')[0].trim() || 'Mobile App';
    const userAgent = req.headers.get('user-agent') || 'Watillo Mobile';

    const details = {
      employee_id: employeeId,
      employee_name: employeeName,
      reason_code: reasonCode,
      reason_label: enrichedLabel,
      score_delta: riskDef.points,
      total_score_30d: totalScore,
      occurrences_30d: occurrences,
      tier,
      device_id: deviceId,
      ...extra,
    };

    const entryHash = crypto
      .createHash('sha256')
      .update(
        JSON.stringify({
          prev_hash: prevHash,
          org_id: orgId,
          event_type: 'FRAUD_SUSPICION',
          severity,
          actor_identifier: employeeId,
          ip_address: ipAddress,
          created_at: createdAt,
          details,
        })
      )
      .digest('hex');

    const { error: insertErr } = await supabase.from('pointage_audit_logs').insert({
      org_id: orgId,
      org_code: orgCode,
      event_type: 'FRAUD_SUSPICION',
      severity,
      actor_name: employeeName,
      actor_identifier: employeeId,
      ip_address: ipAddress,
      user_agent: userAgent,
      details,
      prev_hash: prevHash,
      entry_hash: entryHash,
      created_at: createdAt,
    });

    if (insertErr) {
      return NextResponse.json({ success: false, error: insertErr.message }, { status: 500 });
    }

    let pushSent = false;
    if (tier === 'MODERATE' || tier === 'CRITICAL') {
      const pushRes = await sendFcmTopicNotification({
        orgId,
        topicOverride: getManagerFcmTopic(orgId),
        title:
          tier === 'CRITICAL'
            ? `Alerte Anti-Fraude Critique — ${employeeName}`
            : `Suspicion Anti-Fraude — ${employeeName}`,
        body: `${enrichedLabel} (Score 30j : ${totalScore} pts)`,
        data: {
          type: 'FRAUD_SUSPICION',
          tier,
          org_id: orgId,
          employee_id: employeeId,
          reason_code: reasonCode,
        },
      });
      pushSent = pushRes.sent;
    }

    return NextResponse.json({
      success: true,
      tier,
      push_sent: pushSent,
      occurrences_30d: occurrences,
      total_score_30d: totalScore,
      score_delta: riskDef.points,
      message:
        tier === 'CRITICAL'
          ? 'Alerte Fraude Critique transmise au Gérant.'
          : tier === 'MODERATE'
            ? 'Suspicion modérée enregistrée (2e avertissement).'
            : 'Anomalie mineure journalisée (tolérance 1er essai).',
    });
  } catch (err: any) {
    return NextResponse.json(
      { success: false, error: err?.message || 'Erreur signalement suspicion' },
      { status: 500 }
    );
  }
}
