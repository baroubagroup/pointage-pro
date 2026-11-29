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

    const { data, error } = await supabase
      .from('pointage_audit_logs')
      .select('id, severity, actor_name, actor_identifier, details, created_at')
      .eq('org_id', orgId)
      .eq('event_type', 'FRAUD_SUSPICION')
      .gte('created_at', sinceIso)
      .order('created_at', { ascending: false })
      .limit(300);

    if (error) {
      return NextResponse.json({ success: false, error: error.message }, { status: 500 });
    }

    const byEmployee: Record<string, any> = {};
    for (const row of data || []) {
      const det = (row.details || {}) as Record<string, any>;
      const empId = String(det.employee_id || row.actor_identifier || 'unknown');
      const empName = String(det.employee_name || row.actor_name || 'Collaborateur');
      const pts = Number(det.score_delta) || 20;

      if (!byEmployee[empId]) {
        byEmployee[empId] = {
          employee_id: empId,
          employee_name: empName,
          occurrences: 0,
          total_score: 0,
          tier: 'LOW' as 'LOW' | 'MODERATE' | 'CRITICAL',
          last_reason: det.reason_label || det.reason_code || 'Anomalie',
          last_at: row.created_at,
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

    const suspects = Object.values(byEmployee).sort((a: any, b: any) => b.total_score - a.total_score);

    return NextResponse.json(
      {
        success: true,
        window_days: 30,
        total_events: (data || []).length,
        critical_count: suspects.filter((s: any) => s.tier === 'CRITICAL').length,
        moderate_count: suspects.filter((s: any) => s.tier === 'MODERATE').length,
        suspects,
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
