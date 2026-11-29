import { NextRequest, NextResponse } from 'next/server';
import { getManagerFcmTopic, sendFcmTopicNotification } from '@/lib/firebase-fcm';

export const dynamic = 'force-dynamic';

/**
 * POST /api/justifications/notify
 * Notifie l'application Watillo Gérant via FCM lorsqu'un collaborateur soumet un justificatif ou une correction.
 */
export async function POST(req: NextRequest) {
  try {
    const body = await req.json();
    const orgId = typeof body.org_id === 'string' ? body.org_id.trim() : '';
    const employeeName = typeof body.employee_name === 'string' && body.employee_name.trim()
      ? body.employee_name.trim()
      : 'Collaborateur';
    const category = typeof body.category === 'string' && body.category.trim()
      ? body.category.trim()
      : 'Justificatif';
    const reason = typeof body.reason === 'string' ? body.reason.trim() : '';

    if (!orgId) {
      return NextResponse.json(
        { success: false, error: 'org_id est obligatoire.' },
        { status: 400 }
      );
    }

    const preview = reason.length > 95 ? `${reason.slice(0, 92)}...` : reason;
    const fcmResult = await sendFcmTopicNotification({
      orgId,
      topicOverride: getManagerFcmTopic(orgId),
      title: `Arbitrage RH : ${employeeName}`,
      body: preview ? `${category} — ${preview}` : `Nouvelle demande (${category}) à arbitrer.`,
      data: {
        type: 'NEW_JUSTIFICATION',
        org_id: orgId,
        employee_name: employeeName,
        category,
      },
    });

    return NextResponse.json({
      success: true,
      fcm: fcmResult,
    });
  } catch (err: any) {
    return NextResponse.json(
      { success: false, error: err?.message || 'Erreur notification justification' },
      { status: 500 }
    );
  }
}
