'use client';

import { useState, useEffect, useMemo, useCallback } from 'react';
import Link from 'next/link';
import { Header } from '@/components/header';
import { createClient } from '@/lib/supabase/client';
import { resolveOrgPlan } from '@/lib/plans';
import {
  Users,
  Clock,
  ShieldCheck,
  RefreshCw,
  CheckCircle2,
  AlertTriangle,
  LogIn,
  LogOut,
  Coffee,
  MapPin,
  ChevronRight,
  Calendar,
  ArrowRight,
  X,
  FileSpreadsheet,
  Smartphone,
  Trophy,
  ClipboardCheck,
  Award,
} from 'lucide-react';

interface Punch {
  id: string;
  name: string;
  matricule?: string;
  role: string;
  site_name: string;
  punch_type: string;
  time: string;
  full_date: string;
  distance: string;
  distance_meters: number;
  latitude: number;
  longitude: number;
  accuracy: number;
  status: 'VALIDATED' | 'LATE' | 'FLAGGED';
  flags: string[];
  device: string;
  device_id: string;
  wifi_bssid: string | null;
  is_assisted: boolean;
  face_confidence?: number;
}

type PeriodOption = 'TODAY' | 'YESTERDAY' | 'WEEK' | 'MONTH';

function parseHHMMToMin(hhmm?: string | null): number {
  const m = String(hhmm || '08:00').match(/^(\d{1,2}):(\d{2})/);
  if (!m) return 8 * 60;
  return Number(m[1]) * 60 + Number(m[2]);
}

function getLocalDayKey(date: Date): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export default function DashboardPage() {
  const [punches, setPunches] = useState<Punch[]>([]);
  const [allLogs, setAllLogs] = useState<any[]>([]);
  const [totalEmployeesCount, setTotalEmployeesCount] = useState<number>(0);
  const [sitesCount, setSitesCount] = useState<number>(0);
  const [pendingJustifsCount, setPendingJustifsCount] = useState<number>(0);
  const [primarySchedule, setPrimarySchedule] = useState<{
    name: string;
    morningStart: string;
    toleranceMin: number;
  }>({ name: 'Standard', morningStart: '08:00', toleranceMin: 15 });
  const [orgMeta, setOrgMeta] = useState<{
    name: string;
    code: string;
    secConfig: Record<string, any> | null;
  }>({ name: '', code: '', secConfig: null });
  const [loading, setLoading] = useState(false);
  const [period, setPeriod] = useState<PeriodOption>('TODAY');
  const [selectedPunch, setSelectedPunch] = useState<Punch | null>(null);
  const [showOnboardingBanner, setShowOnboardingBanner] = useState(false);
  const [dismissedSetup, setDismissedSetup] = useState(false);

  const monthBadgeLabel = useMemo(() => {
    const raw = new Date().toLocaleDateString('fr-FR', { month: 'short', year: 'numeric' });
    return raw.charAt(0).toUpperCase() + raw.slice(1);
  }, []);

  useEffect(() => {
    if (typeof window !== 'undefined') {
      const params = new URLSearchParams(window.location.search);
      if (params.get('onboarding') === 'success') {
        setShowOnboardingBanner(true);
      }
    }
  }, []);

  const fetchDashboardData = useCallback(async () => {
    setLoading(true);
    try {
      const supabase = createClient();
      const activeOrgId =
        typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;

      if (!activeOrgId) {
        setLoading(false);
        return;
      }

      const [orgRes, sitesRes, schedRes, empRes, justifRes, logsRes] = await Promise.all([
        supabase
          .from('pointage_organizations')
          .select('id, name, org_code, security_config')
          .eq('id', activeOrgId)
          .maybeSingle(),
        supabase
          .from('pointage_establishments')
          .select('id, name, is_active')
          .eq('org_id', activeOrgId),
        supabase
          .from('pointage_schedules')
          .select('name, morning_start, tolerance_minutes')
          .eq('org_id', activeOrgId)
          .eq('is_active', true)
          .limit(1)
          .maybeSingle(),
        supabase
          .from('pointage_employees')
          .select('id', { count: 'exact', head: true })
          .eq('org_id', activeOrgId)
          .eq('is_active', true),
        supabase
          .from('pointage_justifications')
          .select('id', { count: 'exact', head: true })
          .eq('org_id', activeOrgId)
          .eq('status', 'PENDING'),
        supabase
          .from('pointage_logs')
          .select(
            `
            *,
            pointage_employees (
              full_name,
              role,
              employee_matricule,
              device_model
            ),
            pointage_establishments (
              name
            )
          `
          )
          .eq('org_id', activeOrgId)
          .order('recorded_at_utc', { ascending: false })
          .limit(200),
      ]);

      if (orgRes.data) {
        setOrgMeta({
          name: orgRes.data.name || '',
          code: orgRes.data.org_code || '',
          secConfig: (orgRes.data.security_config as Record<string, any>) || null,
        });
      }

      setSitesCount((sitesRes.data || []).length);
      if (schedRes.data) {
        setPrimarySchedule({
          name: schedRes.data.name || 'Standard',
          morningStart: String(schedRes.data.morning_start || '08:00').slice(0, 5),
          toleranceMin: Number(schedRes.data.tolerance_minutes ?? 15),
        });
      }

      setTotalEmployeesCount(empRes.count || 0);
      setPendingJustifsCount(justifRes.count || 0);

      const data = logsRes.data;
      if (data && data.length > 0) {
        setAllLogs(data);

        const mapped: Punch[] = data.map((d: any) => {
          const punchDate = new Date(d.recorded_at_utc || d.created_at);
          const timeStr = punchDate.toLocaleTimeString('fr-FR', {
            hour: '2-digit',
            minute: '2-digit',
          });
          const fullDateStr = punchDate.toLocaleString('fr-FR', {
            day: '2-digit',
            month: '2-digit',
            year: 'numeric',
            hour: '2-digit',
            minute: '2-digit',
            second: '2-digit',
          });

          let punchType = (d.punch_type || 'CHECK_IN').toUpperCase();
          if (punchType === 'IN' || punchType === 'CHECKIN') punchType = 'CHECK_IN';
          if (punchType === 'OUT' || punchType === 'CHECKOUT') punchType = 'CHECK_OUT';
          if (punchType === 'BREAKSTART' || punchType === 'BREAK_START' || punchType === 'BREAK')
            punchType = 'BREAK_START';
          if (punchType === 'BREAKEND' || punchType === 'BREAK_END') punchType = 'BREAK_END';

          const flagsList: string[] = [];
          if (Array.isArray(d.flag_reasons) && d.flag_reasons.length > 0) {
            d.flag_reasons.forEach((f: string) => flagsList.push(f));
          } else {
            if (d.distance_to_site_meters !== null && d.distance_to_site_meters !== undefined) {
              flagsList.push(`GPS_${Math.round(d.distance_to_site_meters)}m`);
            }
            if (d.wifi_bssid) flagsList.push('WIFI_VERIFIE');
            if (d.is_mock_location === false) flagsList.push('GPS_INTEGRE');
          }

          let punchStatus: 'VALIDATED' | 'LATE' | 'FLAGGED' = 'VALIDATED';
          if (d.status === 'FLAGGED' || d.status === 'SUSPECT' || d.is_mock_location) {
            punchStatus = 'FLAGGED';
          } else if (
            d.status === 'LATE' ||
            flagsList.some((f) => f.includes('RETARD') || f.includes('LATE'))
          ) {
            punchStatus = 'LATE';
          }

          const distMeters = Math.round(d.distance_to_site_meters || 0);

          return {
            id: d.id,
            name: d.pointage_employees?.full_name || 'Collaborateur',
            matricule: d.pointage_employees?.employee_matricule || undefined,
            role:
              d.pointage_employees?.role === 'EMPLOYEE'
                ? 'Collaborateur'
                : d.pointage_employees?.role || 'Collaborateur',
            site_name: d.pointage_establishments?.name || 'Site Principal',
            punch_type: punchType,
            time: timeStr,
            full_date: fullDateStr,
            distance: `${distMeters}m du site`,
            distance_meters: distMeters,
            latitude: d.latitude || 0,
            longitude: d.longitude || 0,
            accuracy: Math.round((d.accuracy_meters || 5) * 10) / 10,
            status: punchStatus,
            flags: flagsList.length > 0 ? flagsList : ['VALIDE_SUR_SITE'],
            device: d.device_model || d.pointage_employees?.device_model || 'Smartphone Android',
            device_id: d.device_id || 'ID-CERTIFIE',
            wifi_bssid: d.wifi_bssid || null,
            is_assisted: d.is_assisted ?? false,
            face_confidence: d.face_match_confidence
              ? Math.round(d.face_match_confidence * 100) / 100
              : undefined,
          };
        });

        setPunches(mapped);
      } else {
        setAllLogs([]);
        setPunches([]);
      }
    } catch (err) {
      console.warn('Dashboard load error:', err);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchDashboardData();
    const onOrgUpdated = () => fetchDashboardData();
    window.addEventListener('pointage_org_updated', onOrgUpdated);

    const supabase = createClient();
    const channel = supabase
      .channel('realtime_dashboard_cockpit')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'pointage_logs' }, () => {
        fetchDashboardData();
      })
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'pointage_justifications' },
        () => {
          fetchDashboardData();
        }
      )
      .subscribe();

    return () => {
      window.removeEventListener('pointage_org_updated', onOrgUpdated);
      supabase.removeChannel(channel);
    };
  }, [fetchDashboardData]);

  // Filtrage strict par fenêtre temporelle (zéro substitution sur les anciennes périodes)
  const filteredRawLogs = useMemo(() => {
    const now = new Date();
    const todayKey = getLocalDayKey(now);
    const yesterdayDate = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    const yesterdayKey = getLocalDayKey(yesterdayDate);
    const currentMonth = now.getMonth();
    const currentYear = now.getFullYear();

    return allLogs.filter((l: any) => {
      const dt = new Date(l.recorded_at_utc || l.created_at);
      if (Number.isNaN(dt.getTime())) return false;
      const dayKey = getLocalDayKey(dt);
      if (period === 'TODAY') return dayKey === todayKey;
      if (period === 'YESTERDAY') return dayKey === yesterdayKey;
      if (period === 'WEEK') {
        const diffMs = now.getTime() - dt.getTime();
        return diffMs >= 0 && diffMs <= 7 * 86400000;
      }
      return dt.getMonth() === currentMonth && dt.getFullYear() === currentYear;
    });
  }, [allLogs, period]);

  const periodStats = useMemo(() => {
    const labels: Record<PeriodOption, string> = {
      TODAY: "Aujourd'hui",
      YESTERDAY: 'Hier',
      WEEK: '7 derniers jours',
      MONTH: `Ce mois (${monthBadgeLabel})`,
    };

    const totalCount = Math.max(0, totalEmployeesCount);
    const presentEmpSet = new Set(
      filteredRawLogs.map((l: any) => l.employee_id).filter(Boolean)
    );
    const presentCount =
      totalCount > 0 ? Math.min(totalCount, presentEmpSet.size) : presentEmpSet.size;

    const arrivalLogs = filteredRawLogs.filter((l: any) => {
      const pt = String(l.punch_type || 'CHECK_IN').toUpperCase();
      return pt === 'CHECK_IN' || pt === 'IN' || pt === 'CHECKIN';
    });

    const lateArrivalEmpIds = new Set<string>();
    const startMin = parseHHMMToMin(primarySchedule.morningStart);

    arrivalLogs.forEach((l: any) => {
      const dt = new Date(l.recorded_at_utc || l.created_at);
      const min = dt.getHours() * 60 + dt.getMinutes();
      const reasons: string[] = Array.isArray(l.flag_reasons) ? l.flag_reasons : [];
      const isLate =
        l.status === 'LATE' ||
        reasons.some((r) => r.includes('RETARD') || r.includes('LATE')) ||
        min - startMin > primarySchedule.toleranceMin;
      if (isLate && l.employee_id) {
        lateArrivalEmpIds.add(l.employee_id);
      }
    });

    const lateCount = lateArrivalEmpIds.size;
    const presenceRate =
      totalCount > 0 ? Math.min(100, Math.round((presentCount / totalCount) * 100)) : 0;
    const hasArrivalData = presentCount > 0;
    const onTimeRate = hasArrivalData
      ? Math.max(0, Math.round(((presentCount - lateCount) / presentCount) * 100))
      : null;

    // Heures réellement mesurées sur les paires entrée / sortie de chaque journée
    const byEmpDay: Record<string, number[]> = {};
    filteredRawLogs.forEach((l: any) => {
      if (!l.employee_id) return;
      const dt = new Date(l.recorded_at_utc || l.created_at);
      const k = `${l.employee_id}_${getLocalDayKey(dt)}`;
      if (!byEmpDay[k]) byEmpDay[k] = [];
      byEmpDay[k].push(dt.getTime());
    });

    let totalMinutesWorked = 0;
    Object.values(byEmpDay).forEach((timestamps) => {
      if (timestamps.length >= 2) {
        const minTs = Math.min(...timestamps);
        const maxTs = Math.max(...timestamps);
        if (maxTs > minTs) {
          totalMinutesWorked += Math.round((maxTs - minTs) / 60000);
        }
      }
    });
    const totalHours = Math.round((totalMinutesWorked / 60) * 10) / 10;

    return {
      label: labels[period],
      presentCount,
      totalCount,
      presenceRate,
      onTimeRate,
      hasArrivalData,
      lateCount,
      totalHours,
      totalPunches: filteredRawLogs.length,
    };
  }, [filteredRawLogs, totalEmployeesCount, period, monthBadgeLabel, primarySchedule]);

  // Répartition réelle des arrivées par tranche par rapport à l'horaire configuré
  const arrivalBuckets = useMemo(() => {
    const startMin = parseHHMMToMin(primarySchedule.morningStart);
    const tol = primarySchedule.toleranceMin;
    const buckets = [
      { key: 'early', label: 'En avance', sub: `<= ${primarySchedule.morningStart}`, count: 0, color: 'bg-emerald-500' },
      { key: 'ontime', label: 'Tolérance', sub: `+1 à ${tol}m`, count: 0, color: 'bg-[#2563EB]' },
      { key: 'light', label: 'Léger', sub: `+${tol + 1} à ${tol + 15}m`, count: 0, color: 'bg-amber-500' },
      { key: 'medium', label: 'Retard', sub: `+${tol + 16} à ${tol + 45}m`, count: 0, color: 'bg-orange-500' },
      { key: 'high', label: 'Critique', sub: `> +${tol + 45}m`, count: 0, color: 'bg-rose-500' },
    ];

    const firstArrivalPerEmpDay: Record<string, Date> = {};
    filteredRawLogs.forEach((l: any) => {
      const pt = String(l.punch_type || 'CHECK_IN').toUpperCase();
      if (pt !== 'CHECK_IN' && pt !== 'IN' && pt !== 'CHECKIN') return;
      if (!l.employee_id) return;
      const dt = new Date(l.recorded_at_utc || l.created_at);
      const key = `${l.employee_id}_${getLocalDayKey(dt)}`;
      if (!firstArrivalPerEmpDay[key] || dt < firstArrivalPerEmpDay[key]) {
        firstArrivalPerEmpDay[key] = dt;
      }
    });

    Object.values(firstArrivalPerEmpDay).forEach((dt) => {
      const min = dt.getHours() * 60 + dt.getMinutes();
      const diff = min - startMin;
      if (diff <= 0) buckets[0].count += 1;
      else if (diff <= tol) buckets[1].count += 1;
      else if (diff <= tol + 15) buckets[2].count += 1;
      else if (diff <= tol + 45) buckets[3].count += 1;
      else buckets[4].count += 1;
    });

    const maxBucket = Math.max(1, ...buckets.map((b) => b.count));
    const totalArrivals = buckets.reduce((acc, b) => acc + b.count, 0);

    return { buckets, maxBucket, totalArrivals };
  }, [filteredRawLogs, primarySchedule]);

  const planInfo = useMemo(() => resolveOrgPlan(orgMeta.secConfig), [orgMeta.secConfig]);
  const latestPunch = punches.length > 0 ? punches[0] : null;
  const needsSetup = !dismissedSetup && (showOnboardingBanner || sitesCount === 0 || totalEmployeesCount === 0);

  return (
    <div className="space-y-6">
      <Header
        title="Cockpit Direction"
        subtitle={
          orgMeta.name
            ? `Pilotage en temps réel • ${orgMeta.name}`
            : 'Vue consolidée des présences, retards et activité de votre équipe'
        }
        actionButton={
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={fetchDashboardData}
              disabled={loading}
              className="p-2 text-slate-600 hover:text-slate-900 bg-white border border-slate-200/90 rounded-xl transition cursor-pointer"
              title="Actualiser les données"
            >
              <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
            </button>
            <Link
              href="/pointages"
              className="flex items-center gap-1.5 bg-[#1D4ED8] hover:bg-blue-700 text-white font-bold text-xs px-3.5 py-2 rounded-xl transition shadow-sm"
            >
              <span>Journal Complet</span>
              <ArrowRight className="w-3.5 h-3.5" />
            </Link>
          </div>
        }
      />

      {/* ==================== GUIDE D'INSTALLATION EXPRESS (SI SETUP INCOMPLET) ==================== */}
      {needsSetup && (
        <div className="rounded-3xl bg-gradient-to-r from-[#0B1224] via-[#10265E] to-[#1D4ED8] p-6 text-white shadow-lg border border-blue-400/20">
          <div className="flex items-start justify-between gap-4">
            <div className="space-y-2 flex-1">
              <div className="flex flex-wrap items-center gap-2">
                <span className="px-2.5 py-0.5 rounded-full bg-emerald-400 text-slate-950 text-[10px] font-black uppercase tracking-wider">
                  {showOnboardingBanner ? 'Espace prêt • Essai 14 jours actif' : 'Démarrage rapide'}
                </span>
                {orgMeta.code && (
                  <span className="text-[11px] font-mono font-black bg-white/10 border border-white/20 px-2.5 py-0.5 rounded-lg text-amber-300">
                    Code Entreprise : {orgMeta.code}
                  </span>
                )}
              </div>

              <h3 className="text-lg sm:text-xl font-black tracking-tight">
                Finalisez la mise en route de votre entreprise en 3 étapes
              </h3>
              <p className="text-xs text-blue-100/90 max-w-2xl leading-relaxed">
                Vos collaborateurs pourront pointer dès que votre premier site (GPS ou Wi-Fi) et leur fiche d’effectif seront actifs.
              </p>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-2">
                <Link
                  href="/parametres?tab=sites"
                  className="p-3.5 rounded-2xl bg-white/10 hover:bg-white/15 border border-white/15 flex items-center justify-between transition group"
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <MapPin className={`w-4 h-4 shrink-0 ${sitesCount > 0 ? 'text-emerald-300' : 'text-amber-300'}`} />
                    <div className="min-w-0">
                      <span className="text-xs font-extrabold block truncate">1. Zone GPS / Wi-Fi</span>
                      <span className="text-[10px] text-blue-200 block">
                        {sitesCount > 0 ? `${sitesCount} site configuré` : 'À calibrer'}
                      </span>
                    </div>
                  </div>
                  <ChevronRight className="w-4 h-4 text-white/60 group-hover:translate-x-0.5 transition shrink-0" />
                </Link>

                <Link
                  href="/employes"
                  className="p-3.5 rounded-2xl bg-white/10 hover:bg-white/15 border border-white/15 flex items-center justify-between transition group"
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <Users className={`w-4 h-4 shrink-0 ${totalEmployeesCount > 0 ? 'text-emerald-300' : 'text-amber-300'}`} />
                    <div className="min-w-0">
                      <span className="text-xs font-extrabold block truncate">2. Effectif équipe</span>
                      <span className="text-[10px] text-blue-200 block">
                        {totalEmployeesCount > 0
                          ? `${totalEmployeesCount} collaborateur${totalEmployeesCount > 1 ? 's' : ''}`
                          : 'Ajouter votre équipe'}
                      </span>
                    </div>
                  </div>
                  <ChevronRight className="w-4 h-4 text-white/60 group-hover:translate-x-0.5 transition shrink-0" />
                </Link>

                <Link
                  href="/apk"
                  className="p-3.5 rounded-2xl bg-white/10 hover:bg-white/15 border border-white/15 flex items-center justify-between transition group"
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <Smartphone className="w-4 h-4 shrink-0 text-sky-300" />
                    <div className="min-w-0">
                      <span className="text-xs font-extrabold block truncate">3. Apps Android</span>
                      <span className="text-[10px] text-blue-200 block">Watillo &amp; Watillo Gérant</span>
                    </div>
                  </div>
                  <ChevronRight className="w-4 h-4 text-white/60 group-hover:translate-x-0.5 transition shrink-0" />
                </Link>
              </div>
            </div>

            <button
              type="button"
              onClick={() => {
                setDismissedSetup(true);
                setShowOnboardingBanner(false);
              }}
              className="p-1.5 rounded-xl bg-white/10 hover:bg-white/20 text-white/80 hover:text-white cursor-pointer transition shrink-0"
              title="Masquer ce guide"
            >
              <X className="w-4 h-4" />
            </button>
          </div>
        </div>
      )}

      {/* ==================== BARRE DE PÉRIODE DYNAMIQUE ==================== */}
      <div className="bg-white px-4 py-3 rounded-2xl border border-slate-200/80 shadow-2xs flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2 text-xs font-bold text-slate-700">
          <Calendar className="w-4 h-4 text-[#1D4ED8]" />
          <span>Période affichée :</span>
          <span className="text-slate-400 font-medium hidden sm:inline">
            • Horaire de référence : {primarySchedule.morningStart} (tolérance {primarySchedule.toleranceMin} min)
          </span>
        </div>

        <div className="flex flex-wrap items-center gap-1 bg-[#F4F7FD] p-1 rounded-xl text-xs font-bold">
          {(
            [
              { id: 'TODAY', label: "Aujourd'hui", live: true },
              { id: 'YESTERDAY', label: 'Hier', live: false },
              { id: 'WEEK', label: '7 derniers jours', live: false },
              { id: 'MONTH', label: `Ce mois (${monthBadgeLabel})`, live: false },
            ] as const
          ).map((item) => {
            const active = period === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => setPeriod(item.id)}
                className={`px-3 py-1.5 rounded-lg transition cursor-pointer flex items-center gap-1.5 ${
                  active
                    ? 'bg-white text-[#1D4ED8] shadow-xs border border-slate-200/70'
                    : 'text-slate-600 hover:text-slate-900'
                }`}
              >
                {item.live && <span className="w-1.5 h-1.5 rounded-full bg-emerald-500" />}
                <span>{item.label}</span>
              </button>
            );
          })}
        </div>
      </div>

      {/* ==================== 4 CARTES KPI RÉELLES ==================== */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="bg-white p-5 rounded-3xl border border-slate-200/80 shadow-xs space-y-2.5">
          <div className="flex items-center justify-between text-slate-500 text-xs">
            <span className="font-semibold">Présences ({periodStats.label})</span>
            <Users className="w-4 h-4 text-[#1D4ED8]" />
          </div>
          <div className="flex items-baseline gap-2">
            <span className="text-3xl font-black text-slate-900">{periodStats.presentCount}</span>
            <span className="text-xs font-semibold text-slate-400">
              / {periodStats.totalCount} attendus
            </span>
          </div>
          <div className="flex items-center gap-2 pt-0.5">
            <div className="flex-1 bg-slate-100 rounded-full h-1.5 overflow-hidden">
              <div
                className="bg-[#1D4ED8] h-full rounded-full transition-all duration-500"
                style={{ width: `${periodStats.presenceRate}%` }}
              />
            </div>
            <span className="text-[11px] font-bold text-[#1D4ED8]">{periodStats.presenceRate}%</span>
          </div>
        </div>

        <div className="bg-white p-5 rounded-3xl border border-slate-200/80 shadow-xs space-y-2.5">
          <div className="flex items-center justify-between text-slate-500 text-xs">
            <span className="font-semibold">Ponctualité Réelle</span>
            <CheckCircle2 className="w-4 h-4 text-emerald-600" />
          </div>
          <div className="flex items-baseline gap-2">
            <span className="text-3xl font-black text-emerald-600">
              {periodStats.hasArrivalData ? `${periodStats.onTimeRate}%` : '—'}
            </span>
            <span className="text-xs font-semibold text-slate-400">
              {periodStats.hasArrivalData ? "à l'heure" : 'aucune arrivée'}
            </span>
          </div>
          <p className="text-[11px] text-slate-500 pt-0.5">
            Tolérance configurée : <strong className="text-slate-700">{primarySchedule.toleranceMin} min</strong>
          </p>
        </div>

        <div className="bg-white p-5 rounded-3xl border border-slate-200/80 shadow-xs space-y-2.5">
          <div className="flex items-center justify-between text-slate-500 text-xs">
            <span className="font-semibold">Retards Enregistrés</span>
            <AlertTriangle className="w-4 h-4 text-amber-500" />
          </div>
          <div className="flex items-baseline gap-2">
            <span className="text-3xl font-black text-amber-600">{periodStats.lateCount}</span>
            <span className="text-xs font-semibold text-slate-400">
              {periodStats.lateCount > 1 ? 'collaborateurs' : 'collaborateur'}
            </span>
          </div>
          <p className="text-[11px] pt-0.5">
            <Link href="/justifications" className="text-[#1D4ED8] font-bold hover:underline">
              {pendingJustifsCount > 0
                ? `${pendingJustifsCount} justificatif(s) à arbitrer →`
                : 'Ouvrir les justifications →'}
            </Link>
          </p>
        </div>

        <div className="bg-white p-5 rounded-3xl border border-slate-200/80 shadow-xs space-y-2.5">
          <div className="flex items-center justify-between text-slate-500 text-xs">
            <span className="font-semibold">Heures Enregistrées</span>
            <Clock className="w-4 h-4 text-indigo-600" />
          </div>
          <div className="flex items-baseline gap-2">
            <span className="text-3xl font-black text-slate-900">{periodStats.totalHours}h</span>
            <span className="text-xs font-semibold text-slate-400">
              ({periodStats.totalPunches} pointages)
            </span>
          </div>
          <p className="text-[11px] text-slate-500 pt-0.5">
            <Link href="/releves" className="text-emerald-700 font-bold hover:underline">
              Voir les relevés de paie &rarr;
            </Link>
          </p>
        </div>
      </div>

      {/* ==================== ANALYTIQUE RÉELLE : ASSIDUITÉ & RÉPARTITION ==================== */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-stretch">
        {/* Donut d'Assiduité Réelle */}
        <div className="lg:col-span-4 bg-white p-6 rounded-3xl border border-slate-200/80 shadow-xs flex flex-col justify-between space-y-4">
          <div className="flex items-center justify-between">
            <h3 className="font-black text-sm text-slate-900">Assiduité sur la période</h3>
            <span className="text-[11px] font-bold text-[#1D4ED8] bg-blue-50 px-2.5 py-0.5 rounded-full">
              {periodStats.label}
            </span>
          </div>

          <div className="flex items-center justify-center py-3">
            <div className="relative w-36 h-36 flex items-center justify-center">
              <svg className="w-full h-full -rotate-90" viewBox="0 0 36 36">
                <circle cx="18" cy="18" r="15.915" fill="transparent" stroke="#F1F5F9" strokeWidth="3.5" />
                {periodStats.hasArrivalData && (
                  <>
                    <circle
                      cx="18"
                      cy="18"
                      r="15.915"
                      fill="transparent"
                      stroke="#10B981"
                      strokeWidth="3.5"
                      strokeDasharray={`${periodStats.onTimeRate || 0} 100`}
                      strokeLinecap="round"
                    />
                    {(periodStats.onTimeRate || 0) < 100 && (
                      <circle
                        cx="18"
                        cy="18"
                        r="15.915"
                        fill="transparent"
                        stroke="#F59E0B"
                        strokeWidth="3.5"
                        strokeDasharray={`${100 - (periodStats.onTimeRate || 0)} 100`}
                        strokeDashoffset={`-${periodStats.onTimeRate || 0}`}
                        strokeLinecap="round"
                      />
                    )}
                  </>
                )}
              </svg>
              <div className="absolute flex flex-col items-center">
                <span className="text-2xl font-black text-slate-900">
                  {periodStats.hasArrivalData ? `${periodStats.onTimeRate}%` : '—'}
                </span>
                <span className="text-[10px] font-bold text-slate-400 uppercase">Ponctuels</span>
              </div>
            </div>
          </div>

          <div className="space-y-2 text-xs pt-3 border-t border-slate-100">
            <div className="flex items-center justify-between">
              <span className="flex items-center gap-2 text-slate-600">
                <span className="w-2.5 h-2.5 rounded-full bg-emerald-500" />
                Arrivées conformes
              </span>
              <span className="font-extrabold text-slate-900">
                {periodStats.hasArrivalData
                  ? `${Math.max(0, periodStats.presentCount - periodStats.lateCount)} agent(s)`
                  : '0'}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="flex items-center gap-2 text-slate-600">
                <span className="w-2.5 h-2.5 rounded-full bg-amber-500" />
                Retards constatés
              </span>
              <span className="font-extrabold text-amber-600">{periodStats.lateCount} agent(s)</span>
            </div>
          </div>
        </div>

        {/* Distribution réelle des heures d'arrivée */}
        <div className="lg:col-span-8 bg-white p-6 rounded-3xl border border-slate-200/80 shadow-xs flex flex-col justify-between space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h3 className="font-black text-sm text-slate-900">
                Répartition réelle des arrivées ({primarySchedule.name})
              </h3>
              <p className="text-[11px] text-slate-500">
                Comparaison automatique à l’horaire d’ouverture ({primarySchedule.morningStart})
              </p>
            </div>
            <span className="text-[11px] font-bold text-slate-600 bg-[#F4F7FD] border border-slate-200 px-3 py-1 rounded-xl">
              {arrivalBuckets.totalArrivals} arrivée{arrivalBuckets.totalArrivals > 1 ? 's' : ''} analysée{arrivalBuckets.totalArrivals > 1 ? 's' : ''}
            </span>
          </div>

          {arrivalBuckets.totalArrivals === 0 ? (
            <div className="flex-1 min-h-[176px] rounded-2xl bg-[#F4F7FD] border border-dashed border-slate-200 flex flex-col items-center justify-center p-6 text-center space-y-2">
              <Clock className="w-7 h-7 text-slate-400" />
              <p className="text-xs font-bold text-slate-700">
                Aucune arrivée enregistrée sur cette période ({periodStats.label})
              </p>
              <p className="text-[11px] text-slate-500 max-w-md">
                Dès les premiers pointages matinaux sur mobile, le graphique se remplira automatiquement selon votre planning de {primarySchedule.morningStart}.
              </p>
            </div>
          ) : (
            <div className="grid grid-cols-5 gap-3 h-44 items-end pt-4 pb-1 px-1">
              {arrivalBuckets.buckets.map((bucket) => {
                const heightPct =
                  bucket.count === 0
                    ? 8
                    : Math.max(16, Math.round((bucket.count / arrivalBuckets.maxBucket) * 100));
                return (
                  <div key={bucket.key} className="flex flex-col items-center gap-1.5 h-full justify-end">
                    <span className="text-xs font-black text-slate-800">{bucket.count}</span>
                    <div
                      className={`w-full max-w-[56px] rounded-xl transition-all duration-300 ${
                        bucket.count === 0 ? 'bg-slate-100' : bucket.color
                      }`}
                      style={{ height: `${heightPct}%` }}
                    />
                    <div className="text-center">
                      <span className="text-[10px] font-bold text-slate-700 block leading-tight">
                        {bucket.label}
                      </span>
                      <span className="text-[9px] font-mono text-slate-400 block">
                        {bucket.sub}
                      </span>
                    </div>
                  </div>
                );
              })}
            </div>
          )}

          <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-slate-500 pt-3 border-t border-slate-100">
            <span>
              Ouverture officielle : <strong className="text-slate-800">{primarySchedule.morningStart}</strong>
            </span>
            <span>
              Tolérance : <strong className="text-slate-800">{primarySchedule.toleranceMin} minutes</strong>
            </span>
          </div>
        </div>
      </div>

      {/* ==================== COLONNES ÉQUILIBRÉES : FLUX LIVE + PILOTAGE ENTREPRISE ==================== */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
        {/* Colonne Gauche : Flux en direct */}
        <div className="lg:col-span-7 bg-white rounded-3xl border border-slate-200/80 shadow-xs p-6 space-y-4">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2.5">
              <span className="relative flex h-2.5 w-2.5">
                <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-emerald-400 opacity-75" />
                <span className="relative inline-flex rounded-full h-2.5 w-2.5 bg-emerald-500" />
              </span>
              <h3 className="font-black text-sm text-slate-900">Derniers Pointages en Direct</h3>
            </div>
            <Link
              href="/pointages"
              className="text-xs font-bold text-[#1D4ED8] hover:underline flex items-center gap-1"
            >
              <span>Tout afficher</span>
              <ArrowRight className="w-3.5 h-3.5" />
            </Link>
          </div>

          {punches.length > 0 ? (
            <div className="divide-y divide-slate-100">
              {punches.slice(0, 6).map((punch) => (
                <div
                  key={punch.id}
                  onClick={() => setSelectedPunch(punch)}
                  className="py-3 px-2 -mx-2 flex items-center justify-between hover:bg-[#F4F7FD] rounded-2xl transition cursor-pointer group"
                >
                  <div className="flex items-center gap-3 min-w-0">
                    <div
                      className={`w-9 h-9 rounded-xl flex items-center justify-center text-xs shrink-0 font-bold ${
                        punch.punch_type === 'CHECK_IN'
                          ? 'bg-emerald-100 text-emerald-700'
                          : punch.punch_type === 'CHECK_OUT'
                            ? 'bg-blue-100 text-[#1D4ED8]'
                            : 'bg-amber-100 text-amber-700'
                      }`}
                    >
                      {punch.punch_type === 'CHECK_IN' ? (
                        <LogIn className="w-4 h-4" />
                      ) : punch.punch_type === 'CHECK_OUT' ? (
                        <LogOut className="w-4 h-4" />
                      ) : (
                        <Coffee className="w-4 h-4" />
                      )}
                    </div>
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5">
                        <span className="font-bold text-xs text-slate-900 truncate group-hover:text-[#1D4ED8] transition">
                          {punch.name}
                        </span>
                        {punch.matricule && (
                          <span className="font-mono text-[9px] text-slate-500 bg-slate-100 px-1.5 py-0.5 rounded">
                            {punch.matricule}
                          </span>
                        )}
                      </div>
                      <span className="text-[11px] text-slate-400 block truncate">
                        {punch.site_name} • {punch.distance}
                      </span>
                    </div>
                  </div>

                  <div className="flex items-center gap-3 shrink-0">
                    <div className="text-right">
                      <span className="font-mono font-bold text-xs text-slate-800 block">
                        {punch.time}
                      </span>
                      <span
                        className={`text-[9px] font-extrabold uppercase px-2 py-0.5 rounded-full ${
                          punch.status === 'VALIDATED'
                            ? 'bg-emerald-100 text-emerald-800'
                            : punch.status === 'LATE'
                              ? 'bg-amber-100 text-amber-800'
                              : 'bg-rose-100 text-rose-800'
                        }`}
                      >
                        {punch.status === 'VALIDATED'
                          ? 'Conforme'
                          : punch.status === 'LATE'
                            ? 'Retard'
                            : 'Alerte'}
                      </span>
                    </div>
                    <ChevronRight className="w-4 h-4 text-slate-300 group-hover:text-[#1D4ED8] transition" />
                  </div>
                </div>
              ))}
            </div>
          ) : (
            <div className="py-12 px-4 text-center rounded-2xl bg-[#F4F7FD] border border-dashed border-slate-200 space-y-3">
              <Clock className="w-8 h-8 text-slate-400 mx-auto" />
              <div>
                <p className="text-sm font-bold text-slate-800">Aucun pointage reçu pour le moment</p>
                <p className="text-xs text-slate-500 mt-1 max-w-sm mx-auto leading-relaxed">
                  Dès qu’un collaborateur se pointe sur site avec l’app Watillo, sa présence apparaît ici en direct.
                </p>
              </div>
              <Link
                href="/employes"
                className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#1D4ED8] hover:bg-blue-700 text-white font-bold text-xs shadow-sm transition"
              >
                <span>Gérer mes collaborateurs &rarr;</span>
              </Link>
            </div>
          )}
        </div>

        {/* Colonne Droite : Focus dernier pointage + Santé Organisation + 4 Raccourcis */}
        <div className="lg:col-span-5 space-y-4">
          <div className="bg-gradient-to-br from-[#0B1224] to-[#13224A] text-white rounded-3xl p-6 shadow-md space-y-4 border border-slate-800">
            <div className="flex items-center justify-between">
              <span className="text-[10px] uppercase font-bold tracking-wider px-2.5 py-0.5 rounded-full bg-emerald-500/20 text-emerald-300 border border-emerald-400/30">
                Dernier Pointage Reçu
              </span>
              <span className="font-mono text-xs text-slate-300">
                {latestPunch ? latestPunch.time : 'En attente'}
              </span>
            </div>

            {latestPunch ? (
              <>
                <div>
                  <h4 className="font-black text-lg text-white">{latestPunch.name}</h4>
                  <p className="text-xs text-slate-300">
                    {latestPunch.role} • {latestPunch.site_name}
                  </p>
                </div>

                <div className="grid grid-cols-2 gap-2.5 text-xs font-mono pt-2 border-t border-white/10">
                  <div className="bg-white/5 p-2.5 rounded-xl border border-white/10">
                    <span className="text-[10px] text-slate-400 block">Position Site</span>
                    <span className="text-emerald-300 font-bold">{latestPunch.distance}</span>
                  </div>
                  <div className="bg-white/5 p-2.5 rounded-xl border border-white/10">
                    <span className="text-[10px] text-slate-400 block">Smartphone</span>
                    <span className="text-slate-100 font-bold truncate block">{latestPunch.device}</span>
                  </div>
                </div>

                <button
                  type="button"
                  onClick={() => setSelectedPunch(latestPunch)}
                  className="w-full flex items-center justify-center gap-1.5 bg-[#2563EB] hover:bg-blue-600 text-white font-bold text-xs py-2.5 rounded-xl transition cursor-pointer"
                >
                  <span>Inspecter le justificatif complet</span>
                  <ArrowRight className="w-3.5 h-3.5" />
                </button>
              </>
            ) : (
              <div className="py-3 space-y-1.5">
                <p className="text-xs font-bold text-white">Prêt à recevoir les pointages</p>
                <p className="text-[11px] text-slate-300 leading-relaxed">
                  Partagez le code <strong className="text-amber-300 font-mono">{orgMeta.code || 'ORG-...'}</strong> et l’APK Watillo à vos équipes.
                </p>
              </div>
            )}
          </div>

          {/* Santé Organisation & Raccourcis Rapides 2x2 */}
          <div className="bg-white rounded-3xl border border-slate-200/80 shadow-xs p-5 space-y-4">
            <div className="flex items-center justify-between border-b border-slate-100 pb-3">
              <div className="flex items-center gap-2">
                <Award className="w-4 h-4 text-[#1D4ED8]" />
                <span className="text-xs font-black text-slate-900">{planInfo.plan.name}</span>
              </div>
              <Link
                href="/parametres?tab=abonnement"
                className="text-[11px] font-bold text-[#1D4ED8] hover:underline"
              >
                {planInfo.maxEmployees === null
                  ? `${totalEmployeesCount} / Illimité`
                  : `${totalEmployeesCount} / ${planInfo.maxEmployees} places`}
              </Link>
            </div>

            <div className="grid grid-cols-2 gap-2.5 text-xs">
              <Link
                href="/employes"
                className="p-3 bg-[#F4F7FD] hover:bg-blue-50/70 rounded-2xl border border-slate-200/70 transition group"
              >
                <Users className="w-4 h-4 text-[#1D4ED8] mb-1.5" />
                <span className="font-bold text-slate-900 block group-hover:text-[#1D4ED8] transition">
                  Effectif ({totalEmployeesCount})
                </span>
                <span className="text-[10px] text-slate-500">Ajouter / Enrôler</span>
              </Link>

              <Link
                href="/parametres?tab=sites"
                className="p-3 bg-[#F4F7FD] hover:bg-blue-50/70 rounded-2xl border border-slate-200/70 transition group"
              >
                <MapPin className="w-4 h-4 text-emerald-600 mb-1.5" />
                <span className="font-bold text-slate-900 block group-hover:text-emerald-700 transition">
                  Sites ({sitesCount})
                </span>
                <span className="text-[10px] text-slate-500">Zones GPS &amp; Wi-Fi</span>
              </Link>

              <Link
                href="/classement"
                className="p-3 bg-[#F4F7FD] hover:bg-amber-50/70 rounded-2xl border border-slate-200/70 transition group"
              >
                <Trophy className="w-4 h-4 text-amber-500 mb-1.5" />
                <span className="font-bold text-slate-900 block group-hover:text-amber-700 transition">
                  Cartes VIP
                </span>
                <span className="text-[10px] text-slate-500">Classement &amp; Scores</span>
              </Link>

              <Link
                href="/justifications"
                className="p-3 bg-[#F4F7FD] hover:bg-blue-50/70 rounded-2xl border border-slate-200/70 transition group"
              >
                <ClipboardCheck className="w-4 h-4 text-indigo-600 mb-1.5" />
                <span className="font-bold text-slate-900 block group-hover:text-indigo-700 transition">
                  Arbitrage ({pendingJustifsCount})
                </span>
                <span className="text-[10px] text-slate-500">Retards &amp; Congés</span>
              </Link>
            </div>
          </div>
        </div>
      </div>

      {/* ==================== MODAL DÉTAIL POINTAGE ==================== */}
      {selectedPunch && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-950/60 backdrop-blur-sm">
          <div className="bg-white rounded-3xl shadow-2xl max-w-lg w-full p-6 space-y-5 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between pb-3 border-b border-slate-100">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-2xl bg-blue-100 text-[#1D4ED8] flex items-center justify-center font-bold">
                  <ShieldCheck className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="font-black text-base text-slate-900">Détail du Pointage Certifié</h3>
                  <p className="text-xs text-slate-500">Preuve horodatée, zone et appareil lié</p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setSelectedPunch(null)}
                className="p-1.5 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100 transition cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="space-y-4 text-xs">
              <div className="bg-slate-50 p-4 rounded-2xl border border-slate-100 space-y-2">
                <div className="flex justify-between">
                  <span className="text-slate-400">Collaborateur :</span>
                  <span className="font-extrabold text-slate-900">{selectedPunch.name}</span>
                </div>
                {selectedPunch.matricule && (
                  <div className="flex justify-between">
                    <span className="text-slate-400">Matricule :</span>
                    <span className="font-mono font-bold text-[#1D4ED8]">{selectedPunch.matricule}</span>
                  </div>
                )}
                <div className="flex justify-between">
                  <span className="text-slate-400">Date &amp; Heure :</span>
                  <span className="font-mono font-bold text-slate-800">{selectedPunch.full_date}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">Site :</span>
                  <span className="font-semibold text-slate-700">{selectedPunch.site_name}</span>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-2 font-mono">
                <div className="bg-slate-50 p-3 rounded-xl border border-slate-100">
                  <span className="text-slate-400 block text-[10px]">Position GPS</span>
                  <span className="font-bold text-slate-800">
                    {selectedPunch.latitude.toFixed(5)}, {selectedPunch.longitude.toFixed(5)}
                  </span>
                </div>
                <div className="bg-slate-50 p-3 rounded-xl border border-slate-100">
                  <span className="text-slate-400 block text-[10px]">Distance Site</span>
                  <span className="font-bold text-emerald-600">{selectedPunch.distance}</span>
                </div>
              </div>

              <div className="bg-slate-50 p-3.5 rounded-2xl border border-slate-100 space-y-1.5 font-mono text-[11px]">
                <div className="flex justify-between">
                  <span className="text-slate-400">Modèle :</span>
                  <span className="font-semibold text-slate-800">{selectedPunch.device}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">Identifiant matériel :</span>
                  <span className="font-bold text-[#1D4ED8]">{selectedPunch.device_id}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">Réseau Wi-Fi :</span>
                  <span className="font-semibold text-slate-800">
                    {selectedPunch.wifi_bssid || 'Zone GPS validée'}
                  </span>
                </div>
              </div>
            </div>

            <div className="pt-3 border-t border-slate-100 flex justify-end">
              <button
                type="button"
                onClick={() => setSelectedPunch(null)}
                className="px-4 py-2 bg-slate-100 hover:bg-slate-200 text-slate-700 font-bold text-xs rounded-xl transition cursor-pointer"
              >
                Fermer
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
