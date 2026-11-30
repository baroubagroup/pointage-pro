import { NextRequest, NextResponse } from 'next/server';
import crypto from 'crypto';
import { createClient } from '@/lib/supabase/server';

export const dynamic = 'force-dynamic';

/**
 * POST /api/fraud/dismiss
 * Acquitte / ferme une alerte anti-fraude (ou toutes) sans altérer le journal SHA-256.
 * Si une nouvelle fraude survient après l'horodatage d'acquittement, l'alerte réapparaît aussitôt.
 */
export async function POST(req: NextRequest) {
  try {
    const body = await req.json();
    const orgId = typeof body.org_id === 'string' ? body.org_id.trim() : '';
    const employeeId = typeof body.employee_id === 'string' ? body.employee_id.trim() : '';
    const dismissAll = body.dismiss_all === true;
    const managerName = typeof body.manager_name === 'string' && body.manager_name.trim()
      ? body.manager_name.trim()
      : 'Direction / Gérant';

    if (!orgId || (!employeeId && !dismissAll)) {
      return NextResponse.json(
        { success: false, error: 'org_id et (employee_id ou dismiss_all) sont requis.' },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const { data: orgData, error: fetchErr } = await supabase
      .from('pointage_organizations')
      .select('id, org_code, security_config')
      .eq('id', orgId)
      .maybeSingle();

    if (fetchErr || !orgData) {
      return NextResponse.json(
        { success: false, error: fetchErr?.message || 'Organisation introuvable.' },
        { status: 404 }
      );
    }

    const nowIso = new Date().toISOString();
    const sc = (orgData.security_config && typeof orgData.security_config === 'object')
      ? { ...(orgData.security_config as Record<string, any>) }
      : {};
    const ackMap = (sc.acknowledged_fraud_employees && typeof sc.acknowledged_fraud_employees === 'object')
      ? { ...(sc.acknowledged_fraud_employees as Record<string, string>) }
      : {};

    if (dismissAll) {
      sc.acknowledged_all_fraud_before = nowIso;
    } else if (employeeId) {
      ackMap[employeeId] = nowIso;
    }
    sc.acknowledged_fraud_employees = ackMap;

    const { error: patchErr } = await supabase
      .from('pointage_organizations')
      .update({ security_config: sc })
      .eq('id', orgId);

    if (patchErr) {
      return NextResponse.json({ success: false, error: patchErr.message }, { status: 500 });
    }

    // Journaliser l'acquittement dans l'audit SHA-256 pour traçabilité
    const { data: latestRow } = await supabase
      .from('pointage_audit_logs')
      .select('entry_hash')
      .order('created_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    const prevHash = latestRow?.entry_hash || 'GENESIS';
    const details = {
      dismiss_all: dismissAll,
      target_employee_id: employeeId || null,
      acknowledged_at: nowIso,
      manager_name: managerName,
    };
    const entryHash = crypto
      .createHash('sha256')
      .update(
        JSON.stringify({
          prev_hash: prevHash,
          org_id: orgId,
          event_type: 'FRAUD_ALERT_ACKNOWLEDGED',
          severity: 'INFO',
          actor_identifier: employeeId || 'ALL',
          created_at: nowIso,
          details,
        })
      )
      .digest('hex');

    await supabase.from('pointage_audit_logs').insert({
      org_id: orgId,
      org_code: orgData.org_code,
      event_type: 'FRAUD_ALERT_ACKNOWLEDGED',
      severity: 'INFO',
      actor_name: managerName,
      actor_identifier: employeeId || 'ALL',
      details,
      prev_hash: prevHash,
      entry_hash: entryHash,
      created_at: nowIso,
    });

    return NextResponse.json({
      success: true,
      acknowledged_at: nowIso,
      dismiss_all: dismissAll,
      employee_id: employeeId || null,
    });
  } catch (err: any) {
    return NextResponse.json(
      { success: false, error: err?.message || 'Erreur acquittement alerte' },
      { status: 500 }
    );
  }
}
