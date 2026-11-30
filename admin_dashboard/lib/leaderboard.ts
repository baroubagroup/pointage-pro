export type LeaderboardPeriod = 'today' | 'yesterday' | 'week' | 'month' | 'year' | 'custom';

export type LeaderboardGrade = 'Irréprochable' | 'Exemplaire' | 'Régulier' | 'Hors cadence';

export interface LeaderboardCriteria {
  track_arrival: boolean;
  track_breaks: boolean;
  track_departure: boolean;
}

export interface LeaderboardEntry {
  rank: number;
  prev_rank: number;
  rank_delta: number;
  employee_id: string;
  full_name: string;
  matricule: string;
  establishment_id: string;
  expected_days: number;
  present_days: number;
  excused_leave_days: number;
  on_time_count: number;
  exact_on_time_days: number;
  in_tolerance_days: number;
  avg_early_minutes: number;
  total_early_minutes: number;
  late_count: number;
  justified_late_count: number;
  absent_days: number;
  late_minutes: number;
  break_issue_count: number;
  missing_break_count: number;
  break_overshoot_minutes: number;
  early_departure_count: number;
  missing_checkout_count: number;
  early_departure_minutes: number;
  absence_hours: number;
  punctuality_rate: number;
  attendance_rate: number;
  trophies: number;
  league: LeaderboardGrade;
}

export function resolveLeaderboardCriteria(securityConfig?: Record<string, any>): LeaderboardCriteria {
  const cfg = securityConfig || {};
  return {
    track_arrival: true,
    track_breaks: cfg.leaderboard_track_breaks === true,
    track_departure: cfg.leaderboard_track_departure === true,
  };
}

function parseClockMinutes(hhmm: string | null | undefined, fallback: number): number {
  if (!hhmm || !hhmm.trim()) return fallback;
  const parts = hhmm.trim().split(':');
  const h = Number.parseInt(parts[0], 10);
  const m = parts.length > 1 ? Number.parseInt(parts[1], 10) : 0;
  if (Number.isNaN(h) || Number.isNaN(m)) return fallback;
  return h * 60 + m;
}

function toAbidjanClock(d: Date): { dateKey: string; minutes: number } {
  // Africa/Abidjan est strictement UTC+0 toute l'année (pas d'heure d'été)
  const dateKey = d.toISOString().slice(0, 10);
  const minutes = d.getUTCHours() * 60 + d.getUTCMinutes();
  return { dateKey, minutes };
}

function normalizePunchType(raw: unknown): 'CHECK_IN' | 'BREAK_START' | 'BREAK_END' | 'CHECK_OUT' | 'OTHER' {
  const s = String(raw || '').trim().toUpperCase();
  if (s === 'CHECK_IN' || s === 'CHECKIN' || s === 'IN') return 'CHECK_IN';
  if (s === 'CHECK_OUT' || s === 'CHECKOUT' || s === 'OUT') return 'CHECK_OUT';
  if (s === 'BREAK_START' || s === 'BREAKSTART' || s === 'BREAK') return 'BREAK_START';
  if (s === 'BREAK_END' || s === 'BREAKEND') return 'BREAK_END';
  return 'OTHER';
}

export function resolveLeaderboardRange(params: {
  period: LeaderboardPeriod;
  customStart?: string | null;
  customEnd?: string | null;
  now?: Date;
}): {
  startDate: Date;
  endDate: Date;
  startIso: string;
  endIso: string;
  prevStartDate: Date;
  prevEndDate: Date;
  prevStartIso: string;
} {
  const now = params.now ? new Date(params.now) : new Date();
  const today = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));

  let start = new Date(today);
  let end = new Date(today);

  switch (params.period) {
    case 'yesterday':
      start.setUTCDate(today.getUTCDate() - 1);
      end = new Date(start);
      break;
    case 'week': {
      const dow = today.getUTCDay() === 0 ? 7 : today.getUTCDay();
      start.setUTCDate(today.getUTCDate() - (dow - 1));
      end = new Date(today);
      break;
    }
    case 'year':
      start = new Date(Date.UTC(today.getUTCFullYear(), 0, 1));
      end = new Date(today);
      break;
    case 'custom': {
      const parsedS = params.customStart ? new Date(`${params.customStart.slice(0, 10)}T00:00:00Z`) : today;
      const parsedE = params.customEnd ? new Date(`${params.customEnd.slice(0, 10)}T00:00:00Z`) : parsedS;
      start = Number.isNaN(parsedS.getTime()) ? today : parsedS;
      end = Number.isNaN(parsedE.getTime()) ? start : parsedE;
      if (end < start) {
        const tmp = start;
        start = end;
        end = tmp;
      }
      if (end > today) end = today;
      break;
    }
    case 'today':
      start = new Date(today);
      end = new Date(today);
      break;
    case 'month':
    default:
      start = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), 1));
      end = new Date(today);
      break;
  }

  const spanDays = Math.max(0, Math.round((end.getTime() - start.getTime()) / 86400000));
  let prevStart = new Date(start);
  let prevEnd = new Date(end);

  if (params.period === 'week') {
    prevStart.setUTCDate(start.getUTCDate() - 7);
    prevEnd.setUTCDate(end.getUTCDate() - 7);
  } else if (params.period === 'month') {
    const prevMonthYear = start.getUTCMonth() === 0 ? start.getUTCFullYear() - 1 : start.getUTCFullYear();
    const prevMonthIdx = start.getUTCMonth() === 0 ? 11 : start.getUTCMonth() - 1;
    const prevLastDay = new Date(Date.UTC(prevMonthYear, prevMonthIdx + 1, 0)).getUTCDate();
    prevStart = new Date(Date.UTC(prevMonthYear, prevMonthIdx, 1));
    prevEnd = new Date(Date.UTC(prevMonthYear, prevMonthIdx, Math.min(end.getUTCDate(), prevLastDay)));
  } else if (params.period === 'year') {
    prevStart = new Date(Date.UTC(start.getUTCFullYear() - 1, 0, 1));
    prevEnd = new Date(Date.UTC(end.getUTCFullYear() - 1, end.getUTCMonth(), end.getUTCDate()));
  } else {
    prevEnd = new Date(start);
    prevEnd.setUTCDate(start.getUTCDate() - 1);
    prevStart = new Date(prevEnd);
    prevStart.setUTCDate(prevEnd.getUTCDate() - spanDays);
  }

  const startUtc = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth(), start.getUTCDate(), 0, 0, 0, 0)).toISOString();
  const endUtc = new Date(Date.UTC(end.getUTCFullYear(), end.getUTCMonth(), end.getUTCDate(), 23, 59, 59, 999)).toISOString();
  const prevStartUtc = new Date(Date.UTC(prevStart.getUTCFullYear(), prevStart.getUTCMonth(), prevStart.getUTCDate(), 0, 0, 0, 0)).toISOString();

  return {
    startDate: start,
    endDate: end,
    startIso: startUtc,
    endIso: endUtc,
    prevStartDate: prevStart,
    prevEndDate: prevEnd,
    prevStartIso: prevStartUtc,
  };
}

export function classifyGrade(trophies: number, punctualityRate: number, presentDays: number): LeaderboardGrade {
  if (presentDays <= 0 || punctualityRate < 75 || trophies < 75) return 'Hors cadence';
  if (punctualityRate >= 100 && trophies >= 100) return 'Irréprochable';
  if (punctualityRate >= 90 && trophies >= 90) return 'Exemplaire';
  return 'Régulier';
}

export function computePunctualityLeaderboard(params: {
  employees: any[];
  schedules: any[];
  logs: any[];
  approvedJustifications?: any[];
  securityConfig?: Record<string, any>;
  startDate: Date;
  endDate: Date;
  siteId?: string;
  now?: Date;
}): LeaderboardEntry[] {
  const {
    employees,
    schedules,
    logs,
    approvedJustifications = [],
    securityConfig = {},
    startDate,
    endDate,
    siteId,
  } = params;
  const nowClock = toAbidjanClock(params.now || new Date());
  const criteria = resolveLeaderboardCriteria(securityConfig);

  const holidayDates = new Set<string>(
    Array.isArray(securityConfig.holidays)
      ? securityConfig.holidays.map((h: any) => String(h?.date || '').slice(0, 10)).filter(Boolean)
      : []
  );

  // Congés et permissions individuels validés par le Gérant : exclus des jours attendus
  const approvedLeaves: any[] = Array.isArray(securityConfig.approved_leaves)
    ? securityConfig.approved_leaves.filter((l: any) => String(l?.status || 'APPROVED').toUpperCase() !== 'CANCELLED')
    : [];

  // Missions terrain actives : adaptent l'horaire attendu du jour pour les participants
  const activeMissions: any[] = Array.isArray(securityConfig.missions)
    ? securityConfig.missions.filter((m: any) => m && m.is_active !== false)
    : [];

  // Justificatifs de retard acceptés (informatif uniquement, les minutes réelles restent intactes)
  const justifiedPunchIds = new Set<string>();
  const justifiedEmpDays = new Set<string>();
  for (const j of approvedJustifications) {
    if (String(j?.status || '').toUpperCase() !== 'APPROVED') continue;
    if (j?.punch_id) justifiedPunchIds.add(String(j.punch_id));
    const empId = String(j?.employee_id || '');
    const rawDate = String(j?.created_at || '').slice(0, 10);
    if (empId && rawDate.length === 10) justifiedEmpDays.add(`${empId}:${rawDate}`);
  }

  const isDateInLeave = (empId: string, dk: string): boolean =>
    approvedLeaves.some((lv) => {
      const targetEmp = String(lv?.employee_id || '');
      const appliesAll = lv?.applies_to_all === true || targetEmp === 'ALL';
      if (!appliesAll && targetEmp !== empId) return false;
      const sd = String(lv?.start_date || '').slice(0, 10);
      const ed = String(lv?.end_date || sd).slice(0, 10);
      return sd.length === 10 && dk >= sd && dk <= ed;
    });

  const missionForEmpDate = (empId: string, dk: string): any | null => {
    for (const m of activeMissions) {
      const sd = String(m?.start_date || '').slice(0, 10);
      const ed = String(m?.end_date || sd).slice(0, 10);
      if (sd.length !== 10 || dk < sd || dk > ed) continue;
      if (m.assign_all === true) return m;
      const ids = Array.isArray(m.employee_ids) ? m.employee_ids.map(String) : [];
      if (ids.includes(empId)) return m;
    }
    return null;
  };

  const scheduleMap = new Map<string, any>();
  for (const s of schedules) {
    if (s?.id) scheduleMap.set(String(s.id), s);
  }

  const punchesByEmpDay = new Map<string, Map<string, any[]>>();
  for (const log of logs) {
    const empId = String(log?.employee_id || '');
    if (!empId) continue;
    const rawDt = log?.recorded_at_utc || log?.created_at;
    const dt = rawDt ? new Date(rawDt) : null;
    if (!dt || Number.isNaN(dt.getTime())) continue;
    const clk = toAbidjanClock(dt);
    if (!punchesByEmpDay.has(empId)) punchesByEmpDay.set(empId, new Map());
    const empDays = punchesByEmpDay.get(empId)!;
    if (!empDays.has(clk.dateKey)) empDays.set(clk.dateKey, []);
    empDays.get(clk.dateKey)!.push({ ...log, _dt: dt, _min: clk.minutes });
  }

  const scopedEmployees = siteId && siteId !== 'ALL'
    ? employees.filter((e) => String(e?.default_establishment_id || '') === siteId)
    : employees;

  const entries: LeaderboardEntry[] = scopedEmployees.map((emp) => {
    const empId = String(emp.id);
    const sched = emp.schedule_id ? scheduleMap.get(String(emp.schedule_id)) : null;
    const workingDays = new Set<number>(
      Array.isArray(sched?.working_days) && sched.working_days.length > 0
        ? sched.working_days.map((n: any) => Number(n))
        : [1, 2, 3, 4, 5]
    );
    const baseCategory = String(sched?.category || '').trim();
    const baseStartMin = parseClockMinutes(sched?.morning_start, 8 * 60);
    const baseTolMin = Number(sched?.tolerance_minutes) || 15;
    const baseLunchStartMin = parseClockMinutes(sched?.lunch_start || sched?.morning_end, 12 * 60);
    const baseLunchEndMin = parseClockMinutes(sched?.lunch_end || sched?.afternoon_start, 14 * 60);
    const baseEndMin = parseClockMinutes(sched?.afternoon_end, 17 * 60);

    const empDayLogs = punchesByEmpDay.get(empId) || new Map<string, any[]>();

    let expectedDays = 0;
    let presentDays = 0;
    let excusedLeaveDays = 0;
    let onTimeCount = 0;
    let exactOnTimeDays = 0;
    let inToleranceDays = 0;
    let totalEarlyMinutes = 0;
    let lateCount = 0;
    let justifiedLateCount = 0;
    let lateMinutes = 0;

    let breakIssueCount = 0;
    let missingBreakCount = 0;
    let breakOvershootMinutes = 0;

    let earlyDepartureCount = 0;
    let missingCheckoutCount = 0;
    let earlyDepartureMinutes = 0;

    let weightedPunctualitySum = 0;
    let expectedHoursAccumulator = 0;

    const cursor = new Date(Date.UTC(startDate.getUTCFullYear(), startDate.getUTCMonth(), startDate.getUTCDate()));
    const limit = new Date(Date.UTC(endDate.getUTCFullYear(), endDate.getUTCMonth(), endDate.getUTCDate()));

    while (cursor <= limit) {
      const jsDow = cursor.getUTCDay();
      const dow = jsDow === 0 ? 7 : jsDow;
      const dk = cursor.toISOString().slice(0, 10);
      const dayLogs = empDayLogs.get(dk) || [];
      const mission = missionForEmpDate(empId, dk);
      const onApprovedLeave = isDateInLeave(empId, dk);
      const isWorkday = (workingDays.has(dow) || mission !== null) && !holidayDates.has(dk);

      if (onApprovedLeave && dayLogs.length === 0) {
        if (isWorkday) excusedLeaveDays += 1;
        cursor.setUTCDate(cursor.getUTCDate() + 1);
        continue;
      }

      const dayCategory = String(mission?.category || baseCategory).trim();
      const startMin = parseClockMinutes(mission?.morning_start, baseStartMin);
      const toleranceMin = Number(mission?.tolerance_minutes ?? baseTolMin) || 15;
      const lunchStartMin = parseClockMinutes(mission?.lunch_start, baseLunchStartMin);
      const lunchEndMin = parseClockMinutes(mission?.lunch_end, baseLunchEndMin);
      const endMin = parseClockMinutes(mission?.afternoon_end, baseEndMin);
      const hasSplitBreak = dayCategory !== 'Continu' && lunchEndMin > lunchStartMin && dayCategory !== 'Arrivée seule' && dayCategory !== 'Départ seul';
      const plannedBreakDuration = Math.max(15, lunchEndMin - lunchStartMin);
      const dayExpectedHrs = Math.max(1, (endMin - startMin - (hasSplitBreak ? plannedBreakDuration : 0)) / 60);

      if (isWorkday) {
        expectedDays += 1;
        expectedHoursAccumulator += dayExpectedHrs;
      }

      if (dayLogs.length > 0) {
        presentDays += 1;
        dayLogs.sort((a: any, b: any) => a._dt.getTime() - b._dt.getTime());

        // 1. Contrôle Arrivée (3 zones: Avant l'heure = 1.0 | Tolérance = 0.80 | Retard = 0.0)
        const checkIn = dayLogs.find((l: any) => normalizePunchType(l.punch_type) === 'CHECK_IN') || dayLogs[0];
        const status = String(checkIn.status || '').toUpperCase();
        const inMin: number = checkIn._min;

        let arrCredit = 0;
        if (inMin <= startMin && status !== 'LATE') {
          arrCredit = 1.0;
          exactOnTimeDays += 1;
          onTimeCount += 1;
          totalEarlyMinutes += Math.min(30, Math.max(0, startMin - inMin));
        } else if (inMin <= startMin + toleranceMin && status !== 'LATE') {
          arrCredit = 0.8;
          inToleranceDays += 1;
          onTimeCount += 1;
        } else {
          arrCredit = 0.0;
          lateCount += 1;
          if ((checkIn.id && justifiedPunchIds.has(String(checkIn.id))) || justifiedEmpDays.has(`${empId}:${dk}`)) {
            justifiedLateCount += 1;
          }
          const recordedLate = Number(checkIn.late_minutes || 0);
          const computedLate = Math.max(1, inMin - (startMin + toleranceMin));
          lateMinutes += recordedLate > 0 ? recordedLate : computedLate;
        }

        // 2. Contrôle Pauses (si activé par le gérant et planning avec pause)
        const breakWindowClosed = dk < nowClock.dateKey || (dk === nowClock.dateKey && nowClock.minutes >= lunchEndMin + 30);
        const evalBreaks = criteria.track_breaks && hasSplitBreak && breakWindowClosed;
        let brkCredit = 1.0;

        if (evalBreaks) {
          const brkOut = dayLogs.find((l: any) => normalizePunchType(l.punch_type) === 'BREAK_START');
          const brkIn = [...dayLogs].reverse().find((l: any) => normalizePunchType(l.punch_type) === 'BREAK_END');
          if (brkOut && brkIn) {
            const earlyLeave = Math.max(0, lunchStartMin - brkOut._min);
            const lateReturn = Math.max(0, brkIn._min - lunchEndMin);
            const extraDur = Math.max(0, (brkIn._min - brkOut._min) - plannedBreakDuration);
            const overshoot = Math.max(earlyLeave + lateReturn, extraDur);
            if (overshoot <= 0) {
              brkCredit = 1.0;
            } else if (overshoot <= 5) {
              brkCredit = 0.75;
              breakOvershootMinutes += overshoot;
            } else {
              brkCredit = 0.0;
              breakIssueCount += 1;
              breakOvershootMinutes += overshoot;
            }
          } else {
            brkCredit = 0.0;
            missingBreakCount += 1;
            breakOvershootMinutes += brkOut ? 45 : 30;
          }
        }

        // 3. Contrôle Heure de départ (si activé par le gérant et journée clôturée)
        const shiftClosed = dk < nowClock.dateKey || (dk === nowClock.dateKey && nowClock.minutes >= endMin + 30);
        const evalDeparture = criteria.track_departure && shiftClosed;
        let depCredit = 1.0;

        if (evalDeparture) {
          const checkOut = [...dayLogs].reverse().find((l: any) => normalizePunchType(l.punch_type) === 'CHECK_OUT');
          if (checkOut) {
            if (checkOut._min >= endMin) {
              depCredit = 1.0;
            } else {
              depCredit = 0.0;
              earlyDepartureCount += 1;
              earlyDepartureMinutes += Math.max(1, endMin - checkOut._min);
            }
          } else {
            depCredit = 0.0;
            missingCheckoutCount += 1;
            earlyDepartureMinutes += 60;
          }
        }

        let dayCredit = arrCredit;
        if (evalBreaks && evalDeparture) {
          dayCredit = arrCredit * 0.50 + brkCredit * 0.20 + depCredit * 0.30;
        } else if (evalDeparture) {
          dayCredit = arrCredit * 0.60 + depCredit * 0.40;
        } else if (evalBreaks) {
          dayCredit = arrCredit * 0.65 + brkCredit * 0.35;
        }
        weightedPunctualitySum += dayCredit;
      }

      cursor.setUTCDate(cursor.getUTCDate() + 1);
    }

    const dailyExpectedHours = expectedDays > 0
      ? expectedHoursAccumulator / expectedDays
      : Math.max(1, (baseEndMin - baseStartMin) / 60);
    const effectiveExpected = Math.max(expectedDays, presentDays);
    const absentDays = Math.max(0, expectedDays - presentDays);
    const attendanceRate = effectiveExpected > 0 ? Math.min(100, Math.round((presentDays / effectiveExpected) * 100)) : 100;
    const punctualityRate =
      effectiveExpected > 0
        ? Math.min(100, Math.round((weightedPunctualitySum / effectiveExpected) * 100))
        : excusedLeaveDays > 0
          ? 100
          : 0;

    const totalExtraPenaltyMinutes = lateMinutes + breakOvershootMinutes + earlyDepartureMinutes;
    const totalLostMinutes = totalExtraPenaltyMinutes + absentDays * Math.round(dailyExpectedHours * 60);
    const absenceHours = Math.round((absentDays * dailyExpectedHours + totalExtraPenaltyMinutes / 60) * 10) / 10;

    const malus = effectiveExpected > 0 ? totalLostMinutes / (2 * effectiveExpected) : 0;
    const trophies =
      effectiveExpected > 0
        ? Math.min(100, Math.round(punctualityRate * 0.85 + attendanceRate * 0.15 - malus))
        : 0;

    const avgEarlyMinutes = exactOnTimeDays > 0 ? Math.round(totalEarlyMinutes / exactOnTimeDays) : 0;

    return {
      rank: 0,
      prev_rank: 0,
      rank_delta: 0,
      employee_id: empId,
      full_name: String(emp.full_name || 'Collaborateur'),
      matricule: String(emp.employee_matricule || ''),
      establishment_id: String(emp.default_establishment_id || ''),
      expected_days: expectedDays,
      present_days: presentDays,
      excused_leave_days: excusedLeaveDays,
      on_time_count: onTimeCount,
      exact_on_time_days: exactOnTimeDays,
      in_tolerance_days: inToleranceDays,
      avg_early_minutes: avgEarlyMinutes,
      total_early_minutes: Math.round(totalEarlyMinutes),
      late_count: lateCount,
      justified_late_count: justifiedLateCount,
      absent_days: absentDays,
      late_minutes: Math.round(lateMinutes),
      break_issue_count: breakIssueCount,
      missing_break_count: missingBreakCount,
      break_overshoot_minutes: Math.round(breakOvershootMinutes),
      early_departure_count: earlyDepartureCount,
      missing_checkout_count: missingCheckoutCount,
      early_departure_minutes: Math.round(earlyDepartureMinutes),
      absence_hours: absenceHours,
      punctuality_rate: punctualityRate,
      attendance_rate: attendanceRate,
      trophies,
      league: classifyGrade(trophies, punctualityRate, presentDays),
    };
  });

  entries.sort((a, b) => {
    if (b.trophies !== a.trophies) return b.trophies - a.trophies;
    if (b.punctuality_rate !== a.punctuality_rate) return b.punctuality_rate - a.punctuality_rate;
    if (a.absent_days !== b.absent_days) return a.absent_days - b.absent_days;
    const lossA = a.late_minutes + a.break_overshoot_minutes + a.early_departure_minutes;
    const lossB = b.late_minutes + b.break_overshoot_minutes + b.early_departure_minutes;
    if (lossA !== lossB) return lossA - lossB;
    if (b.exact_on_time_days !== a.exact_on_time_days) return b.exact_on_time_days - a.exact_on_time_days;
    // Départage intelligent des ex-æquo 100/100 : avance moyenne le matin
    if (b.total_early_minutes !== a.total_early_minutes) return b.total_early_minutes - a.total_early_minutes;
    return a.full_name.localeCompare(b.full_name, 'fr');
  });

  entries.forEach((e, idx) => {
    e.rank = idx + 1;
    e.prev_rank = e.rank;
    e.rank_delta = 0;
  });

  return entries;
}
