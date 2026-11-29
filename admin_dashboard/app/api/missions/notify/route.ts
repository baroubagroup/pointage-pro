import { NextRequest, NextResponse } from 'next/server';
import crypto from 'crypto';
import { createClient } from '@/lib/supabase/server';
import { sendFcmToEmployeeIds, sendFcmTopicNotification } from '@/lib/firebase-fcm';

export const dynamic = 'force-dynamic';

/**
 * POST /api/missions/notify
 * Envoie une notification push FCM ciblée uniquement aux collaborateurs convoqués pour une Mission / Activité.
 */
export async function POST(req: NextRequest) {
  try {
    const body = await req.json();
    const orgId = typeof body.org_id === 'string' ? body.org_id.trim() : '';
    const missionId = typeof body.mission_id === 'string' ? body.mission_id.trim() : '';
    const title = typeof body.title === 'string' && body.title.trim() ? body.title.trim() : 'Mission Terrain';
    const siteName = typeof body.site_name === 'string' && body.site_name.trim() ? body.site_name.trim() : 'Lieu désigné';
    const startDate = typeof body.start_date === 'string' ? body.start_date.trim() : '';
    const endDate = typeof body.end_date === 'string' ? body.end_date.trim() : startDate;
    const morningStart = typeof body.morning_start === 'string' ? body.morning_start.trim() : '08:00';
    const assignAll = body.assign_all === true;
    const employeeIds: string[] = Array.isArray(body.employee_ids)
      ? body.employee_ids.map((e: any) => String(e).trim()).filter(Boolean)
      : [];
    const sender = typeof body.sender === 'string' && body.sender.trim() ? body.sender.trim() : 'Direction / Gérant';

    if (!orgId) {
      return NextResponse.json({ success: false, error: 'org_id obligatoire.' }, { status: 400 });
    }

    const supabase = await createClient();
    const { data: orgData } = await supabase
      .from('pointage_organizations')
      .select('id, name, security_config')
      .eq('id', orgId)
      .maybeSingle();

    const dateLabel = startDate === endDate ? `le ${startDate}` : `du ${startDate} au ${endDate}`;
    const message = `Convocation Mission « ${title} » : rendez-vous à ${siteName} ${dateLabel} à ${morningStart}.`;

    const announcement = {
      id: crypto.randomUUID(),
      message,
      sender,
      sent_at: new Date().toISOString(),
      urgent: true,
      target_mode: assignAll ? 'ALL' : 'CUSTOM',
      target_employee_ids: assignAll ? null : employeeIds,
      target_summary: assignAll ? 'Toute l\'entreprise' : `${employeeIds.length} collaborateur(s) convoqué(s)`,
      mission_id: missionId || undefined,
    };

    if (orgData) {
      const existingConfig =
        orgData.security_config && typeof orgData.security_config === 'object'
          ? { ...(orgData.security_config as Record<string, any>) }
          : {};
      const existingHistory = Array.isArray(existingConfig.broadcast_history)
        ? existingConfig.broadcast_history
        : [];
      await supabase
        .from('pointage_organizations')
        .update({
          security_config: {
            ...existingConfig,
            latest_broadcast: announcement,
            broadcast_history: [announcement, ...existingHistory].slice(0, 20),
          },
        })
        .eq('id', orgId);
    }

    const dataPayload = {
      type: 'EMERGENCY_BROADCAST',
      subtype: 'MISSION_CONVOCATION',
      broadcast_id: announcement.id,
      org_id: orgId,
      mission_id: missionId,
      sender,
      sent_at: announcement.sent_at,
      message,
      target_employee_ids: assignAll ? '' : JSON.stringify(employeeIds),
    };

    const pushTitle = `📍 Convocation : ${title}`;
    if (assignAll) {
      const fcmRes = await sendFcmTopicNotification({
        orgId,
        title: pushTitle,
        body: message,
        data: dataPayload,
      });
      return NextResponse.json({ success: true, targeted: false, fcm: fcmRes, announcement });
    }

    const fcmBatch = await sendFcmToEmployeeIds({
      orgId,
      employeeIds,
      title: pushTitle,
      body: message,
      data: dataPayload,
    });

    return NextResponse.json({
      success: true,
      targeted: true,
      sent_count: fcmBatch.sentCount,
      total_targets: fcmBatch.totalTargets,
      announcement,
    });
  } catch (err: any) {
    return NextResponse.json(
      { success: false, error: err?.message || 'Erreur convocation mission' },
      { status: 500 }
    );
  }
}
