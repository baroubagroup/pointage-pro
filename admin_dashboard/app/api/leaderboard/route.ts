import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';
import {
  computePunctualityLeaderboard,
  LeaderboardPeriod,
  resolveLeaderboardCriteria,
  resolveLeaderboardRange,
} from '@/lib/leaderboard';

export const dynamic = 'force-dynamic';

export async function GET(req: NextRequest) {
  try {
    const sp = req.nextUrl.searchParams;
    const orgId = sp.get('org_id')?.trim();
    if (!orgId) {
      return NextResponse.json({ success: false, error: 'org_id requis' }, { status: 400 });
    }

    const rawPeriod = (sp.get('period') || 'month').toLowerCase();
    const allowedPeriods: LeaderboardPeriod[] = ['today', 'yesterday', 'week', 'month', 'year', 'custom'];
    const period: LeaderboardPeriod = allowedPeriods.includes(rawPeriod as LeaderboardPeriod)
      ? (rawPeriod as LeaderboardPeriod)
      : 'month';

    const { startDate, endDate, startIso, endIso, prevStartDate, prevEndDate, prevStartIso } =
      resolveLeaderboardRange({
        period,
        customStart: sp.get('start'),
        customEnd: sp.get('end'),
      });
    const siteId = sp.get('site_id')?.trim() || 'ALL';

    const supabase = await createClient();
    const [orgRes, empRes, schedRes, logsRes, justifRes] = await Promise.all([
      supabase.from('pointage_organizations').select('id, name, security_config').eq('id', orgId).maybeSingle(),
      supabase.from('pointage_employees').select('*').eq('org_id', orgId).eq('is_active', true).order('full_name', { ascending: true }),
      supabase.from('pointage_schedules').select('*').eq('org_id', orgId).eq('is_active', true),
      supabase
        .from('pointage_logs')
        .select('id, employee_id, punch_type, status, late_minutes, recorded_at_utc, created_at')
        .eq('org_id', orgId)
        .gte('recorded_at_utc', prevStartIso)
        .lte('recorded_at_utc', endIso)
        .limit(10000),
      supabase
        .from('pointage_justifications')
        .select('id, employee_id, punch_id, status, created_at')
        .eq('org_id', orgId)
        .eq('status', 'APPROVED')
        .gte('created_at', prevStartIso)
        .limit(2000),
    ]);

    if (orgRes.error || !orgRes.data) {
      return NextResponse.json({ success: false, error: orgRes.error?.message || 'Organisation introuvable' }, { status: 404 });
    }

    const secCfg = (orgRes.data.security_config || {}) as Record<string, any>;
    const leaderboardEnabled = secCfg.leaderboard_enabled !== false;
    const criteria = resolveLeaderboardCriteria(secCfg);

    const allLogs = logsRes.data || [];
    const approvedJustifications = justifRes.data || [];
    const startMs = new Date(startIso).getTime();
    const prevEndMs = new Date(
      Date.UTC(prevEndDate.getUTCFullYear(), prevEndDate.getUTCMonth(), prevEndDate.getUTCDate(), 23, 59, 59, 999)
    ).getTime();

    const currentLogs: any[] = [];
    const prevLogs: any[] = [];
    for (const log of allLogs) {
      const raw = log?.recorded_at_utc || log?.created_at;
      const t = raw ? new Date(raw).getTime() : NaN;
      if (Number.isNaN(t)) continue;
      if (t >= startMs) currentLogs.push(log);
      if (t <= prevEndMs) prevLogs.push(log);
    }

    const rankings = computePunctualityLeaderboard({
      employees: empRes.data || [],
      schedules: schedRes.data || [],
      logs: currentLogs,
      approvedJustifications,
      securityConfig: secCfg,
      startDate,
      endDate,
      siteId,
    });

    const prevRankings = computePunctualityLeaderboard({
      employees: empRes.data || [],
      schedules: schedRes.data || [],
      logs: prevLogs,
      approvedJustifications,
      securityConfig: secCfg,
      startDate: prevStartDate,
      endDate: prevEndDate,
      siteId,
    });

    const prevRankMap = new Map<string, number>();
    for (const p of prevRankings) {
      prevRankMap.set(p.employee_id, p.rank);
    }
    for (const r of rankings) {
      const prevRank = prevRankMap.get(r.employee_id) ?? r.rank;
      r.prev_rank = prevRank;
      r.rank_delta = prevRank - r.rank;
    }

    return NextResponse.json(
      {
        success: true,
        org_id: orgId,
        leaderboard_enabled: leaderboardEnabled,
        criteria,
        period,
        start_date: startDate.toISOString().slice(0, 10),
        end_date: endDate.toISOString().slice(0, 10),
        rankings,
      },
      { headers: { 'Cache-Control': 'no-store' } }
    );
  } catch (err: any) {
    return NextResponse.json(
      { success: false, error: err?.message || 'Erreur calcul classement' },
      { status: 500 }
    );
  }
}
