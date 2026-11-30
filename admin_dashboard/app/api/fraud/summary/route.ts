import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';

export const dynamic = 'force-dynamic';

export async function GET(req: NextRequest) {
  try {
    const orgId = req.nextUrl.searchParams.get('org_id')?.trim();
    if (!orgId) {
      return NextResponse.json({ success: false, error: 'org_id requis' }, { status: 400 });
    }

    const supabase = await createClient();
    const sinceIso = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000).toISOString();

    const [orgRes, logsRes] = await Promise.all([
      supabase.from('pointage_organizations').select('security_config').eq('id', orgId).maybeSingle(),
      supabase
        .from('pointage_audit_logs')
        .select('id, severity, actor_name, actor_identifier, details, created_at')
        .eq('org_id', orgId)
        .eq('event_type', 'FRAUD_SUSPICION')
        .gte('created_at', sinceIso)
        .order('created_at', { ascending: false })
        .limit(300),
    ]);

    if (logsRes.error) {
      return NextResponse.json({ success: false, error: logsRes.error.message }, { status: 500 });
    }

    const sc = (orgRes.data?.security_config || {}) as Record<string, any>;
    const ackAllBefore = typeof sc.acknowledged_all_fraud_before === 'string' ? sc.acknowledged_all_fraud_before : '';
    const ackMap = (sc.acknowledged_fraud_employees && typeof sc.acknowledged_fraud_employees === 'object')
      ? (sc.acknowledged_fraud_employees as Record<string, string>)
      : {};

    const byEmployee: Record<string, any> = {};
    for (const row of logsRes.data || []) {
      const det = (row.details || {}) as Record<string, any>;
      const empId = String(det.employee_id || row.actor_identifier || 'unknown');
      const empName = String(det.employee_name || row.actor_name || 'Collaborateur');
      const pts = Number(det.score_delta) || 20;

      if (!byEmployee[empId]) {
        const empAck = typeof ackMap[empId] === 'string' ? ackMap[empId] : '';
        const effectiveAck = [ackAllBefore, empAck].filter(Boolean).sort().pop() || '';
        const isAcknowledged = Boolean(effectiveAck && String(row.created_at) <= effectiveAck);

        byEmployee[empId] = {
          employee_id: empId,
          employee_name: empName,
          occurrences: 0,
          total_score: 0,
          tier: 'LOW' as 'LOW' | 'MODERATE' | 'CRITICAL',
          last_reason: det.reason_label || det.reason_code || 'Anomalie',
          last_at: row.created_at,
          is_acknowledged: isAcknowledged,
          acknowledged_at: effectiveAck || null,
          events: [] as any[],
        };
      }
      const grp = byEmployee[empId];
      grp.occurrences += 1;
      grp.total_score += pts;
      grp.tier =
        grp.total_score >= 80 || grp.occurrences >= 3
          ? 'CRITICAL'
          : grp.total_score >= 40 || grp.occurrences === 2
            ? 'MODERATE'
            : 'LOW';
      grp.events.push({
        id: row.id,
        reason_code: det.reason_code,
        reason_label: det.reason_label,
        score_delta: pts,
        severity: row.severity,
        created_at: row.created_at,
      });
    }

    const allSuspects = Object.values(byEmployee).sort((a: any, b: any) => b.total_score - a.total_score);
    const activeSuspects = allSuspects.filter((s: any) => !s.is_acknowledged);
    const totalActiveEvents = activeSuspects.reduce((acc: number, s: any) => acc + Number(s.occurrences || 0), 0);

    return NextResponse.json(
      {
        success: true,
        window_days: 30,
        total_events: (logsRes.data || []).length,
        total_active_events: totalActiveEvents,
        active_count: activeSuspects.length,
        critical_count: activeSuspects.filter((s: any) => s.tier === 'CRITICAL').length,
        moderate_count: activeSuspects.filter((s: any) => s.tier === 'MODERATE').length,
        active_suspects: activeSuspects,
        suspects: allSuspects,
      },
      { headers: { 'Cache-Control': 'no-store' } }
    );
  } catch (err: any) {
    return NextResponse.json(
      { success: false, error: err?.message || 'Erreur lecture suspicions' },
      { status: 500 }
    );
  }
}
