'use client';

import { useState, useEffect, useMemo } from 'react';
import Link from 'next/link';
import { createClient } from '@/lib/supabase/client';
import { WatilloLogo } from '@/components/watillo-logo';
import {
  Smartphone,
  Fingerprint,
  Activity,
  FileCheck2,
  User,
  MapPin,
  Wifi,
  Clock,
  Bell,
  ShieldCheck,
  CheckCircle2,
  Coffee,
  LogOut,
  Users,
  QrCode,
  Sparkles,
  CalendarDays,
  ChevronRight,
  Send,
  AlertTriangle,
  Maximize2,
  X,
  RefreshCw,
  HelpCircle,
  Lock,
  Scan,
  Camera,
  Trophy,
  Info
} from 'lucide-react';

type EmpTab = 'pointage' | 'activite' | 'classement' | 'profil';
type WorkPhase = 'notArrived' | 'working' | 'onBreak' | 'completed';

export default function MaquetteEmployePage() {
  const [deviceFrame, setDeviceFrame] = useState<'phone' | 'fullscreen'>('phone');
  const [screenMode, setScreenMode] = useState<'app' | 'enrollment'>('app');
  const [activeTab, setActiveTab] = useState<EmpTab>('pointage');
  const [enrollTab, setEnrollTab] = useState<'scan' | 'org' | 'reverse'>('org');

  // Données réelles Supabase pour aperçu fidèle (strictement isolé à l'entreprise active)
  const [orgName, setOrgName] = useState('Votre Entreprise');
  const [orgCode, setOrgCode] = useState('ORG-WTL-XXXX');
  const [orgLogo, setOrgLogo] = useState<string | null>(null);
  const [admissionPolicy, setAdmissionPolicy] = useState<'STRICT' | 'MODERATE' | 'OPEN'>('STRICT');
  const [holidays, setHolidays] = useState<any[]>([]);
  const [latestBroadcast, setLatestBroadcast] = useState<any | null>(null);

  const [employees, setEmployees] = useState<any[]>([]);
  const [schedules, setSchedules] = useState<any[]>([]);
  const [scheduleOverridesMap, setScheduleOverridesMap] = useState<Record<string, any>>({});
  const [missions, setMissions] = useState<any[]>([]);
  const [establishmentCoords, setEstablishmentCoords] = useState<{ id?: string; lat: number; lon: number }>({
    lat: 11.247051,
    lon: -4.291915,
  });
  const [selectedEmpId, setSelectedEmpId] = useState<string>('');
  const [punches, setPunches] = useState<any[]>([]);
  const [justifications, setJustifications] = useState<any[]>([]);
  const [liveSyncMode, setLiveSyncMode] = useState<boolean>(false);

  // État interactif du simulateur employé
  const [workPhase, setWorkPhase] = useState<WorkPhase>('notArrived');
  const [dayTimeline, setDayTimeline] = useState<{
    checkIn?: string;
    breakStart?: string;
    breakEnd?: string;
    checkOut?: string;
  }>({});
  const [isInZone, setIsInZone] = useState(true);
  const [distanceMeters, setDistanceMeters] = useState(14);
  const [wifiConnected, setWifiConnected] = useState(true);
  const [nowClock, setNowClock] = useState('--:--:--');

  // Modales interactives
  const [showJustifModal, setShowJustifModal] = useState(false);
  const [justifCategory, setJustifCategory] = useState('Transport / Embouteillage');
  const [justifText, setJustifText] = useState('');
  const [showColleagueModal, setShowColleagueModal] = useState(false);
  const [showAnnouncementsModal, setShowAnnouncementsModal] = useState(false);
  const [toast, setToast] = useState<string | null>(null);

  // Champs aperçu enrôlement sans date de naissance
  const [demoOrgInput, setDemoOrgInput] = useState('ORG-WTL-XXXX');
  const [demoNameInput, setDemoNameInput] = useState('');
  const [demoMatInput, setDemoMatInput] = useState('');
  const [leaderboardItems, setLeaderboardItems] = useState<any[]>([]);
  const [showBaremeModal, setShowBaremeModal] = useState(false);

  const showToast = (msg: string) => {
    setToast(msg);
    setTimeout(() => setToast(null), 3200);
  };

  useEffect(() => {
    const tick = () => {
      setNowClock(
        new Date().toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit', second: '2-digit' })
      );
    };
    tick();
    const id = setInterval(tick, 1000);
    return () => clearInterval(id);
  }, []);

  useEffect(() => {
    const loadPreviewData = async () => {
      try {
        const supabase = createClient();
        const storedOrgId =
          typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
        if (!storedOrgId) return;
        const targetOrgId = storedOrgId;

        const { data: org } = await supabase
          .from('pointage_organizations')
          .select('id, name, org_code, security_config')
          .eq('id', targetOrgId)
          .maybeSingle();

        if (org) {
          setOrgName(org.name || 'Watillo');
          setOrgCode(org.org_code || 'ORG-PRO');
          setDemoOrgInput(org.org_code || 'ORG-PRO');
          const sc = (org.security_config || {}) as Record<string, any>;
          if (sc.org_logo) setOrgLogo(sc.org_logo);
          if (sc.admission_policy) setAdmissionPolicy(sc.admission_policy);
          if (Array.isArray(sc.holidays)) setHolidays(sc.holidays);
          if (sc.latest_broadcast) setLatestBroadcast(sc.latest_broadcast);
          if (sc.schedule_day_overrides && typeof sc.schedule_day_overrides === 'object') {
            setScheduleOverridesMap(sc.schedule_day_overrides);
          }
          if (Array.isArray(sc.missions)) {
            setMissions(sc.missions);
          }
        }

        const { data: ests } = await supabase
          .from('pointage_establishments')
          .select('id, latitude, longitude')
          .eq('org_id', targetOrgId)
          .eq('is_active', true)
          .limit(1);
        if (ests && ests.length > 0) {
          setEstablishmentCoords({
            id: ests[0].id,
            lat: Number(ests[0].latitude) || 11.247051,
            lon: Number(ests[0].longitude) || -4.291915,
          });
        }

        const { data: scheds } = await supabase
          .from('pointage_schedules')
          .select('*')
          .eq('org_id', targetOrgId)
          .eq('is_active', true);
        if (scheds) setSchedules(scheds);

        const { data: emps } = await supabase
          .from('pointage_employees')
          .select('id, full_name, employee_matricule, role, is_enrolled, device_model, face_update_count, default_establishment_id, schedule_id, pointage_establishments(name)')
          .eq('org_id', targetOrgId)
          .eq('is_active', true)
          .order('full_name')
          .limit(30);

        if (emps && emps.length > 0) {
          setEmployees(emps);
          setSelectedEmpId(emps[0].id);
        }

        const { data: logs } = await supabase
          .from('pointage_logs')
          .select('id, punch_type, recorded_at_utc, distance_to_site_meters, status, employee_id')
          .eq('org_id', targetOrgId)
          .order('recorded_at_utc', { ascending: false })
          .limit(80);
        if (logs) setPunches(logs);

        const empIds = (emps || []).map((e: any) => e.id);
        if (empIds.length > 0) {
          const { data: justs } = await supabase
            .from('pointage_justifications')
            .select('id, reason_text, status, created_at, employee_id, review_notes')
            .in('employee_id', empIds)
            .order('created_at', { ascending: false })
            .limit(40);
          if (justs) setJustifications(justs);
        }

        try {
          const lbRes = await fetch(`/api/leaderboard?org_id=${encodeURIComponent(targetOrgId)}`);
          const lbJson = await lbRes.json();
          if (lbJson?.success && Array.isArray(lbJson.leaderboard)) {
            setLeaderboardItems(lbJson.leaderboard);
          }
        } catch {}
      } catch {
        // Fallback silencieux si hors-ligne
      }
    };
    loadPreviewData();
  }, []);

  const currentEmp = useMemo(() => {
    return (
      employees.find((e) => e.id === selectedEmpId) || {
        id: 'demo',
        full_name: 'TRAORE Amadou',
        employee_matricule: 'MAT-2026-001',
        role: 'Collaborateur',
        device_model: 'Android Sécurisé',
        face_update_count: 1,
        pointage_establishments: { name: 'Siège Principal' }
      }
    );
  }, [employees, selectedEmpId]);

  const initials = useMemo(() => {
    const parts = String(currentEmp.full_name || 'CP').trim().split(/\s+/);
    return parts.length >= 2
      ? `${parts[0][0]}${parts[1][0]}`.toUpperCase()
      : parts[0].slice(0, 2).toUpperCase();
  }, [currentEmp.full_name]);

  const empPunches = useMemo(() => {
    if (!selectedEmpId) return punches;
    return punches.filter((p) => p.employee_id === selectedEmpId);
  }, [punches, selectedEmpId]);

  const empJustifications = useMemo(() => {
    if (!selectedEmpId) return justifications;
    return justifications.filter((j) => j.employee_id === selectedEmpId);
  }, [justifications, selectedEmpId]);

  const activeMissionToday = useMemo(() => {
    const now = new Date();
    const todayKey = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
    return missions.find((m) => {
      const start = String(m.start_date || '').slice(0, 10);
      const end = String(m.end_date || start).slice(0, 10);
      if (!start || todayKey < start || todayKey > end) return false;
      if (m.assign_all) return true;
      const ids = Array.isArray(m.employee_ids) ? m.employee_ids.map(String) : [];
      return ids.includes(String(currentEmp.id));
    }) || null;
  }, [missions, currentEmp.id]);

  const effectiveSchedule = useMemo(() => {
    const baseSched = schedules.find((s) => s.id === currentEmp.schedule_id) || schedules[0] || null;
    const jsDay = new Date().getDay();
    const isoDay = jsDay === 0 ? 7 : jsDay;
    const ov = baseSched?.id && scheduleOverridesMap[baseSched.id] ? scheduleOverridesMap[baseSched.id][isoDay] : null;
    const m = activeMissionToday;
    const cat = String(baseSched?.category || 'Fractionné');
    const trackArrival = m ? m.track_arrival !== false : (ov?.track_arrival ?? (cat !== 'Départ seul'));
    const trackDeparture = m ? m.track_departure !== false : (ov?.track_departure ?? (cat !== 'Arrivée seule'));
    const hasBreak = m
      ? Boolean(m.has_break)
      : ov
        ? Boolean(ov.has_break)
        : (cat !== 'Continu' && trackArrival && trackDeparture && Boolean(baseSched?.lunch_start || cat === 'Fractionné'));
    return {
      siteLabel: m?.site_name || currentEmp.pointage_establishments?.name || 'Siège Principal',
      start: m?.morning_start || ov?.morning_start || (baseSched?.morning_start ? String(baseSched.morning_start).slice(0, 5) : '07:30'),
      end: m?.afternoon_end || ov?.afternoon_end || (baseSched?.afternoon_end ? String(baseSched.afternoon_end).slice(0, 5) : '17:30'),
      trackArrival,
      trackDeparture,
      hasBreak,
      missionTitle: m?.title || null,
    };
  }, [schedules, scheduleOverridesMap, currentEmp, activeMissionToday]);

  const earlyCheckInStatus = useMemo(() => {
    const parseMin = (hhmm: string, fallback: number) => {
      const [hRaw, mRaw] = String(hhmm || '').split(':');
      const h = Number(hRaw);
      const m = Number(mRaw || 0);
      if (Number.isNaN(h) || Number.isNaN(m)) return fallback;
      return Math.max(0, Math.min(23, h)) * 60 + Math.max(0, Math.min(59, m));
    };
    const now = new Date();
    const currentMin = now.getHours() * 60 + now.getMinutes();
    const startMin = parseMin(effectiveSchedule.start, 7 * 60 + 30);
    const endMin = parseMin(effectiveSchedule.end, 17 * 60 + 30);
    const earliest = (startMin - 30 + 1440) % 1440;
    const opensAt = `${String(Math.floor(earliest / 60)).padStart(2, '0')}:${String(earliest % 60).padStart(2, '0')}`;
    let locked = false;
    if (effectiveSchedule.trackArrival && workPhase === 'notArrived') {
      if (startMin >= 30) {
        if (currentMin < earliest) locked = true;
        else if (startMin <= 12 * 60 && endMin <= 18 * 60 && currentMin >= 21 * 60) locked = true;
      } else if (currentMin >= startMin + 120 && currentMin < earliest) {
        locked = true;
      }
    }
    return { locked, opensAt };
  }, [effectiveSchedule, workPhase, nowClock]);

  // Synchronise automatiquement la timeline du jour depuis les vrais pointages du jour
  useEffect(() => {
    const todayStr = new Date().toDateString();
    const todayLogs = [...empPunches]
      .filter((p) => new Date(p.recorded_at_utc).toDateString() === todayStr)
      .sort((a, b) => new Date(a.recorded_at_utc).getTime() - new Date(b.recorded_at_utc).getTime());

    if (todayLogs.length === 0) {
      setDayTimeline({});
      setWorkPhase('notArrived');
      return;
    }

    const nextTimeline: { checkIn?: string; breakStart?: string; breakEnd?: string; checkOut?: string } = {};
    for (const log of todayLogs) {
      const hhmm = new Date(log.recorded_at_utc).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
      const pt = String(log.punch_type || '');
      if (pt === 'checkIn') nextTimeline.checkIn = hhmm;
      else if (pt === 'breakStart') nextTimeline.breakStart = hhmm;
      else if (pt === 'breakEnd') nextTimeline.breakEnd = hhmm;
      else if (pt === 'checkOut') nextTimeline.checkOut = hhmm;
    }
    setDayTimeline(nextTimeline);

    if (nextTimeline.checkOut) setWorkPhase('completed');
    else if (nextTimeline.breakStart && !nextTimeline.breakEnd) setWorkPhase('onBreak');
    else if (nextTimeline.checkIn) setWorkPhase('working');
    else setWorkPhase('notArrived');
  }, [empPunches]);

  const handleSimulatePunch = async () => {
    if (workPhase === 'notArrived' && effectiveSchedule.trackArrival && earlyCheckInStatus.locked) {
      showToast(`⏳ Pointage bloqué : prise de poste prévue à ${effectiveSchedule.start}, ouverture à ${earlyCheckInStatus.opensAt} (-30 min).`);
      return;
    }
    if (!isInZone) {
      showToast('⚠️ Hors zone GPS : rapprochez-vous du site ou justifiez votre absence.');
      return;
    }
    const now = new Date();
    const hhmm = now.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
    let nextPunchType: 'checkIn' | 'breakStart' | 'breakEnd' | 'checkOut' | 'reset' = 'checkIn';

    if (workPhase === 'notArrived') {
      nextPunchType = effectiveSchedule.trackArrival ? 'checkIn' : 'checkOut';
    } else if (workPhase === 'working' && effectiveSchedule.hasBreak && !dayTimeline.breakStart) {
      nextPunchType = 'breakStart';
    } else if (workPhase === 'onBreak') {
      nextPunchType = 'breakEnd';
    } else if (workPhase === 'working' && (effectiveSchedule.trackDeparture || !effectiveSchedule.trackArrival)) {
      nextPunchType = 'checkOut';
    } else {
      nextPunchType = 'reset';
    }

    if (nextPunchType === 'reset') {
      setWorkPhase('notArrived');
      setDayTimeline({});
      showToast('🔄 Simulation journée réinitialisée');
      return;
    }

    if (liveSyncMode && currentEmp.id !== 'demo') {
      try {
        const supabase = createClient();
        const storedOrgId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
        if (storedOrgId) {
          const payload = {
            org_id: storedOrgId,
            employee_id: currentEmp.id,
            establishment_id: currentEmp.default_establishment_id || establishmentCoords.id || null,
            punch_type: nextPunchType,
            recorded_at_utc: now.toISOString(),
            synced_at_utc: now.toISOString(),
            is_offline_sync: false,
            latitude: establishmentCoords.lat,
            longitude: establishmentCoords.lon,
            accuracy_meters: 5.0,
            distance_to_site_meters: distanceMeters,
            device_id: 'WEB-EMPLOYEE-PORTAL',
            device_model: 'Watillo Espace Web Collaborateur',
            is_mock_location: false,
            status: 'VERIFIED',
            flag_reasons: ['WEB_PORTAL_SYNC']
          };
          const { data: inserted, error } = await supabase
            .from('pointage_logs')
            .insert([payload])
            .select('id, punch_type, recorded_at_utc, distance_to_site_meters, status, employee_id')
            .single();
          if (error) throw error;
          if (inserted) {
            setPunches((prev) => [inserted, ...prev]);
          }
        }
      } catch (err: any) {
        showToast(`Erreur sync Supabase : ${err?.message || 'échec'}`);
        return;
      }
    } else {
      if (nextPunchType === 'checkIn') {
        setWorkPhase(effectiveSchedule.trackDeparture || effectiveSchedule.hasBreak ? 'working' : 'completed');
        setDayTimeline({ checkIn: hhmm });
      } else if (nextPunchType === 'breakStart') {
        setWorkPhase('onBreak');
        setDayTimeline((p) => ({ ...p, breakStart: hhmm }));
      } else if (nextPunchType === 'breakEnd') {
        setWorkPhase('working');
        setDayTimeline((p) => ({ ...p, breakEnd: hhmm }));
      } else if (nextPunchType === 'checkOut') {
        setWorkPhase('completed');
        setDayTimeline((p) => ({ ...p, checkOut: hhmm }));
      }
    }

    const msgMap = {
      checkIn: `✅ Arrivée enregistrée à ${hhmm}${liveSyncMode ? ' (Synchronisée Supabase)' : ''}`,
      breakStart: `☕ Départ en pause enregistré à ${hhmm}`,
      breakEnd: `⚡ Reprise de poste enregistrée à ${hhmm}`,
      checkOut: `🏁 Fin de journée certifiée à ${hhmm}${liveSyncMode ? ' (Synchronisée Supabase)' : ''}`,
    };
    showToast(msgMap[nextPunchType]);
  };

  const handleCloseDay = async () => {
    const now = new Date();
    const hhmm = now.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
    if (liveSyncMode && currentEmp.id !== 'demo') {
      try {
        const supabase = createClient();
        const storedOrgId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
        if (storedOrgId) {
          const { data: inserted } = await supabase
            .from('pointage_logs')
            .insert([{
              org_id: storedOrgId,
              employee_id: currentEmp.id,
              establishment_id: currentEmp.default_establishment_id || establishmentCoords.id || null,
              punch_type: 'checkOut',
              recorded_at_utc: now.toISOString(),
              synced_at_utc: now.toISOString(),
              is_offline_sync: false,
              latitude: establishmentCoords.lat,
              longitude: establishmentCoords.lon,
              accuracy_meters: 5.0,
              distance_to_site_meters: distanceMeters,
              device_id: 'WEB-EMPLOYEE-PORTAL',
              device_model: 'Watillo Espace Web Collaborateur',
              is_mock_location: false,
              status: 'VERIFIED',
              flag_reasons: ['WEB_PORTAL_SYNC']
            }])
            .select('id, punch_type, recorded_at_utc, distance_to_site_meters, status, employee_id')
            .single();
          if (inserted) setPunches((prev) => [inserted, ...prev]);
        }
      } catch {}
    }
    setWorkPhase('completed');
    setDayTimeline((p) => ({ ...p, checkOut: hhmm }));
    showToast(`🏁 Fin de journée certifiée à ${hhmm}`);
  };

  const handleCreateDemoJustif = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!justifText.trim()) return;
    const reasonText = `[${justifCategory}] ${justifText.trim()}`;
    const storedOrgId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;

    if (liveSyncMode && currentEmp.id !== 'demo' && storedOrgId) {
      try {
        const supabase = createClient();
        const { data: inserted, error } = await supabase
          .from('pointage_justifications')
          .insert([{
            org_id: storedOrgId,
            employee_id: currentEmp.id,
            reason_text: reasonText,
            status: 'PENDING',
          }])
          .select('id, reason_text, status, created_at, employee_id, review_notes')
          .single();
        if (error) throw error;
        if (inserted) setJustifications((prev) => [inserted, ...prev]);
      } catch (err: any) {
        showToast(`Erreur envoi justification : ${err?.message || 'échec'}`);
        return;
      }
    } else {
      setJustifications((prev) => [
        {
          id: `demo-${Date.now()}`,
          employee_id: currentEmp.id,
          reason_text: reasonText,
          status: 'PENDING',
          created_at: new Date().toISOString()
        },
        ...prev
      ]);
    }

    setJustifText('');
    setShowJustifModal(false);
    setActiveTab('activite');
    showToast(
      liveSyncMode
        ? '📩 Justification enregistrée dans Supabase et transmise au Gérant !'
        : '📩 Justification simulée transmise (activez "Mode Live Cloud" pour enregistrer)'
    );
  };

  const progressPct =
    workPhase === 'notArrived' ? 0 : workPhase === 'working' ? 45 : workPhase === 'onBreak' ? 65 : 100;

  return (
    <div className="min-h-screen bg-[#F4F7FD] text-slate-900 p-4 sm:p-6 flex flex-col items-center gap-5">
      {/* Barre de Contrôle Maquette (Parité visuelle avec /maquette-gerant) */}
      <div className="w-full max-w-5xl bg-white border border-slate-200/90 rounded-3xl p-4 shadow-xs flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-2xl bg-[#1D4ED8] text-white flex items-center justify-center shadow-sm">
            <WatilloLogo className="w-7 h-7" color="#FFFFFF" accentColor="#10B981" />
          </div>
          <div>
            <div className="flex items-center gap-2">
              <h1 className="font-black text-sm sm:text-base text-slate-900">
                Watillo — App Employé Mobile
              </h1>
              <span className="px-2 py-0.5 rounded-full bg-blue-50 text-[#1D4ED8] border border-blue-200 text-[10px] font-extrabold">
                Harmonie 100% Watillo Gérant
              </span>
            </div>
            <p className="text-[11px] text-slate-500">
              Même charte Royal Blue #1D4ED8, pilule de navigation unifiée, timeline 4 temps et onglet Demandes en direct.
            </p>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <div className="bg-slate-100 p-1 rounded-xl flex items-center gap-1 text-[11px] font-bold">
            <button
              type="button"
              onClick={() => setScreenMode('app')}
              className={`px-3 py-1.5 rounded-lg transition cursor-pointer ${
                screenMode === 'app' ? 'bg-[#1D4ED8] text-white shadow-xs' : 'text-slate-600'
              }`}
            >
              Espace Employé
            </button>
            <button
              type="button"
              onClick={() => setScreenMode('enrollment')}
              className={`px-3 py-1.5 rounded-lg transition cursor-pointer ${
                screenMode === 'enrollment' ? 'bg-[#1D4ED8] text-white shadow-xs' : 'text-slate-600'
              }`}
            >
              Connexion / Enrôlement
            </button>
          </div>

          <button
            type="button"
            onClick={() => setDeviceFrame((f) => (f === 'phone' ? 'fullscreen' : 'phone'))}
            className="px-3 py-1.5 rounded-xl bg-slate-100 hover:bg-slate-200 text-slate-700 text-[11px] font-bold flex items-center gap-1.5 cursor-pointer"
          >
            <Maximize2 className="w-3.5 h-3.5" />
            <span>{deviceFrame === 'phone' ? 'Élargir' : 'Vue iPhone'}</span>
          </button>

          <Link
            href="/maquette-gerant"
            className="px-3 py-1.5 rounded-xl bg-blue-50 hover:bg-blue-100 text-[#1D4ED8] border border-blue-200 text-[11px] font-extrabold"
          >
            Comparer avec Maquette Gérant →
          </Link>
        </div>
      </div>

      {/* Contrôles de test rapide de la maquette */}
      <div className="w-full max-w-5xl bg-white/80 border border-slate-200 rounded-2xl px-4 py-2.5 flex flex-wrap items-center justify-between gap-2 text-[11px]">
        <div className="flex flex-wrap items-center gap-2">
          <span className="font-extrabold text-slate-500 uppercase tracking-wider text-[10px]">
            Simulateur Réel :
          </span>
          {employees.length > 0 && (
            <select
              value={selectedEmpId}
              onChange={(e) => setSelectedEmpId(e.target.value)}
              className="bg-slate-50 border border-slate-200 rounded-lg px-2 py-1 text-xs font-bold text-slate-800"
            >
              {employees.map((emp) => (
                <option key={emp.id} value={emp.id}>
                  {emp.full_name} ({emp.employee_matricule || 'SANS MAT.'})
                </option>
              ))}
            </select>
          )}
          <button
            type="button"
            onClick={() => setLiveSyncMode((m) => !m)}
            className={`px-2.5 py-1 rounded-lg font-bold border cursor-pointer transition ${
              liveSyncMode
                ? 'bg-emerald-600 text-white border-emerald-700 shadow-xs'
                : 'bg-slate-100 text-slate-700 border-slate-300'
            }`}
          >
            {liveSyncMode ? '🟢 Mode Live Cloud (Écrit sur Supabase)' : '🧪 Mode Démo Simulateur'}
          </button>
          <button
            type="button"
            onClick={() => {
              const next = !isInZone;
              setIsInZone(next);
              setDistanceMeters(next ? 14 : 265);
            }}
            className={`px-2.5 py-1 rounded-lg font-bold border cursor-pointer ${
              isInZone
                ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                : 'bg-rose-50 text-rose-700 border-rose-200'
            }`}
          >
            {isInZone ? '📍 GPS Dans la zone (14m)' : '📍 Simuler Hors Zone (265m)'}
          </button>
          <button
            type="button"
            onClick={() => setWifiConnected((w) => !w)}
            className={`px-2.5 py-1 rounded-lg font-bold border cursor-pointer ${
              wifiConnected
                ? 'bg-blue-50 text-[#1D4ED8] border-blue-200'
                : 'bg-amber-50 text-amber-700 border-amber-200'
            }`}
          >
            {wifiConnected ? '📶 Wi-Fi Bureau OK' : '📶 Hors Wi-Fi'}
          </button>
        </div>
        <span className="text-slate-500 font-medium">
          Organisation connectée : <strong className="text-slate-800">{orgName}</strong> ({orgCode})
        </span>
      </div>

      {/* CADRE SMARTPHONE */}
      <div
        className={`relative bg-[#F8FAFC] border-[8px] border-slate-900 shadow-[0_24px_70px_rgba(15,23,42,0.22)] flex flex-col overflow-hidden transition-all duration-300 ${
          deviceFrame === 'phone'
            ? 'w-full max-w-[392px] h-[790px] rounded-[46px]'
            : 'w-full max-w-[460px] min-h-[820px] rounded-[34px]'
        }`}
      >
        {/* Dynamic Toast */}
        {toast && (
          <div className="absolute top-12 left-4 right-4 z-50 bg-slate-900 text-white text-[11px] font-bold px-3.5 py-2.5 rounded-2xl shadow-xl text-center animate-fadeIn">
            {toast}
          </div>
        )}

        {screenMode === 'enrollment' ? (
          /* ===================== VUE CONNEXION / ENRÔLEMENT SIMPLIFIÉ ===================== */
          <div className="flex-1 overflow-y-auto p-4 space-y-4 bg-[#F4F7FD]">
            {/* Hero Bleu Royal identique Maquette Gérant */}
            <div className="bg-gradient-to-br from-[#1D4ED8] via-[#2563EB] to-[#3B82F6] rounded-3xl p-5 text-white text-center space-y-2 shadow-lg shadow-blue-500/25">
              <div className="w-12 h-12 rounded-2xl bg-white/15 border border-white/25 mx-auto flex items-center justify-center shadow-sm">
                <WatilloLogo className="w-8 h-8" color="#FFFFFF" accentColor="#10B981" />
              </div>
              <h2 className="font-black text-lg tracking-tight">Watillo Collaborateur</h2>
              <p className="text-[11px] text-blue-100">
                Connexion rapide et sécurisée (sans date de naissance)
              </p>
            </div>

            {/* 3 onglets segmentés */}
            <div className="bg-white p-1 rounded-2xl border border-slate-200 grid grid-cols-3 gap-1 text-[10px] font-extrabold">
              {[
                { id: 'scan', label: 'Scanner QR' },
                { id: 'org', label: 'Établissement' },
                { id: 'reverse', label: 'Mode Inverse' }
              ].map((t) => (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => setEnrollTab(t.id as any)}
                  className={`py-2 rounded-xl transition cursor-pointer ${
                    enrollTab === t.id ? 'bg-[#1D4ED8] text-white shadow-xs' : 'text-slate-500'
                  }`}
                >
                  {t.label}
                </button>
              ))}
            </div>

            {enrollTab === 'org' && (
              <div className="bg-white rounded-3xl p-4 border border-slate-200 space-y-3 shadow-xs">
                <div>
                  <span className="font-black text-sm text-slate-900 block">Rejoindre mon Établissement</span>
                  <span className="text-[11px] text-slate-500">
                    Politique détectée automatiquement depuis le code entreprise
                  </span>
                </div>

                <div>
                  <label className="text-[10px] font-extrabold text-slate-500 uppercase block mb-1">
                    Code Établissement *
                  </label>
                  <input
                    value={demoOrgInput}
                    onChange={(e) => setDemoOrgInput(e.target.value.toUpperCase())}
                    className="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2.5 text-xs font-mono font-black text-slate-900"
                  />
                </div>

                {/* Choix test des 3 modes */}
                <div className="flex items-center gap-1 text-[9px] font-bold">
                  {(['STRICT', 'MODERATE', 'OPEN'] as const).map((p) => (
                    <button
                      key={p}
                      type="button"
                      onClick={() => setAdmissionPolicy(p)}
                      className={`flex-1 py-1 rounded-lg border cursor-pointer ${
                        admissionPolicy === p
                          ? 'bg-blue-50 border-[#1D4ED8] text-[#1D4ED8]'
                          : 'bg-slate-50 border-slate-200 text-slate-500'
                      }`}
                    >
                      {p === 'STRICT' ? 'Strict' : p === 'MODERATE' ? 'Approbation' : 'Ouvert'}
                    </button>
                  ))}
                </div>

                <div
                  className={`p-2.5 rounded-xl border text-[10.5px] font-bold ${
                    admissionPolicy === 'OPEN'
                      ? 'bg-emerald-50 border-emerald-200 text-emerald-800'
                      : admissionPolicy === 'MODERATE'
                        ? 'bg-amber-50 border-amber-200 text-amber-800'
                        : 'bg-blue-50 border-blue-200 text-[#1D4ED8]'
                  }`}
                >
                  {admissionPolicy === 'OPEN'
                    ? `${orgName} • Mode Ouvert : accès immédiat sans matricule requis`
                    : admissionPolicy === 'MODERATE'
                      ? `${orgName} • Approbation Gérant : matricule facultatif`
                      : `${orgName} • Mode Strict : matricule officiel requis`}
                </div>

                {admissionPolicy !== 'STRICT' && (
                  <div>
                    <label className="text-[10px] font-extrabold text-slate-500 uppercase block mb-1">
                      Votre Nom & Prénoms
                    </label>
                    <input
                      value={demoNameInput}
                      onChange={(e) => setDemoNameInput(e.target.value)}
                      placeholder="Ex: OUEDRAOGO Moussa"
                      className="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-900"
                    />
                  </div>
                )}

                <div>
                  <label className="text-[10px] font-extrabold text-slate-500 uppercase block mb-1">
                    {admissionPolicy === 'STRICT'
                      ? 'Votre Matricule Officiel *'
                      : 'Matricule (Facultatif si non fourni)'}
                  </label>
                  <input
                    value={demoMatInput}
                    onChange={(e) => setDemoMatInput(e.target.value.toUpperCase())}
                    placeholder={
                      admissionPolicy === 'STRICT'
                        ? 'Ex: MAT-2026-001'
                        : 'Laissez vide si vous n’avez pas de matricule'
                    }
                    className="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs font-mono font-bold text-slate-900"
                  />
                </div>

                <button
                  type="button"
                  onClick={() => {
                    setScreenMode('app');
                    showToast('✅ Connexion simulée avec succès !');
                  }}
                  className="w-full py-3 bg-[#1D4ED8] hover:bg-blue-700 text-white font-extrabold text-xs rounded-2xl shadow-md shadow-blue-500/20 cursor-pointer"
                >
                  {admissionPolicy === 'OPEN'
                    ? 'Rejoindre Maintenant'
                    : admissionPolicy === 'MODERATE'
                      ? 'Envoyer ma Demande au Gérant'
                      : 'Vérifier & Lier ce Smartphone'}
                </button>
              </div>
            )}

            {enrollTab === 'scan' && (
              <div className="bg-white rounded-3xl p-5 border border-slate-200 text-center space-y-3">
                <div className="w-12 h-12 rounded-2xl bg-blue-50 text-[#1D4ED8] mx-auto flex items-center justify-center">
                  <QrCode className="w-6 h-6" />
                </div>
                <p className="font-black text-sm text-slate-900">Scanner QR Code ou Affiche A4</p>
                <p className="text-[11px] text-slate-500">
                  Décode automatiquement les QR codes personnels (PPRO-...) ET les QR d&apos;établissement (?org=...).
                </p>
                <button
                  type="button"
                  onClick={() => {
                    setEnrollTab('org');
                    showToast('📷 QR Code Établissement décodé -> Onglet Établissement pré-rempli');
                  }}
                  className="w-full py-2.5 bg-[#1D4ED8] text-white font-bold text-xs rounded-xl cursor-pointer"
                >
                  Simuler Scan QR Code
                </button>
              </div>
            )}

            {enrollTab === 'reverse' && (
              <div className="bg-white rounded-3xl p-5 border border-slate-200 text-center space-y-3">
                <p className="font-black text-sm text-slate-900">Présenter ce QR au Gérant</p>
                <p className="text-[11px] text-slate-500">
                  Le Gérant scanne votre téléphone depuis Personnel → Scanner Smartphone et votre session s&apos;ouvre en 4 secondes.
                </p>
                <div className="w-36 h-36 mx-auto rounded-2xl bg-slate-100 border-2 border-dashed border-slate-300 flex items-center justify-center">
                  <Scan className="w-12 h-12 text-[#1D4ED8]" />
                </div>
              </div>
            )}
          </div>
        ) : (
          /* ===================== APPLICATION EMPLOYÉ HARMONISÉE ===================== */
          <>
            {/* HEADER FLOTTANT BLEU ROYAL ARRONDI */}
            <div className="px-3 pt-2.5 pb-1 bg-[#F8FAFC] shrink-0">
              <header className="bg-[#1D4ED8] border-2 border-[#60A5FA]/70 text-white px-3.5 py-2.5 rounded-[24px] shadow-[0_8px_20px_rgba(29,78,216,0.22)]">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2.5 min-w-0">
                    {orgLogo ? (
                      <img
                        src={orgLogo}
                        alt={orgName}
                        className="w-9 h-9 rounded-2xl object-cover bg-white border border-white/30 shrink-0"
                      />
                    ) : (
                      <div className="w-9 h-9 rounded-2xl bg-white/15 border border-white/25 flex items-center justify-center font-black text-xs shrink-0">
                        {initials}
                      </div>
                    )}
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5">
                        <span className="font-extrabold text-xs truncate">{currentEmp.full_name}</span>
                        <span className="w-2 h-2 rounded-full bg-emerald-400 shrink-0" />
                      </div>
                      <span className="text-[10px] text-blue-100 block truncate">
                        {orgName} • {currentEmp.employee_matricule || 'Agent'}
                      </span>
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={() => setShowAnnouncementsModal(true)}
                    className="relative w-9 h-9 rounded-2xl bg-white/15 hover:bg-white/25 border border-white/20 flex items-center justify-center transition cursor-pointer shrink-0"
                    title="Annonces de la Direction"
                  >
                    <Bell className="w-4 h-4 text-white" />
                    {latestBroadcast && (
                      <span className="absolute -top-0.5 -right-0.5 w-2.5 h-2.5 rounded-full bg-amber-400 border-2 border-[#1D4ED8]" />
                    )}
                  </button>
                </div>
              </header>
            </div>

            {/* CORPS PRINCIPAL */}
            <div className="flex-1 overflow-y-auto px-3.5 py-3.5 space-y-3 pb-24">
              {/* Bannière Alerte Push Direction si active */}
              {latestBroadcast && activeTab === 'pointage' && (
                <button
                  type="button"
                  onClick={() => setShowAnnouncementsModal(true)}
                  className="w-full text-left p-2.5 rounded-2xl bg-amber-50 border border-amber-200 flex items-center justify-between gap-2 shadow-2xs cursor-pointer"
                >
                  <div className="flex items-center gap-2 min-w-0">
                    <span className="w-7 h-7 rounded-xl bg-amber-500 text-white flex items-center justify-center shrink-0">
                      <Bell className="w-3.5 h-3.5" />
                    </span>
                    <div className="min-w-0">
                      <span className="text-[10px] font-black text-amber-900 block">Annonce Direction</span>
                      <span className="text-[11px] text-amber-800 truncate block">{latestBroadcast.message}</span>
                    </div>
                  </div>
                  <ChevronRight className="w-4 h-4 text-amber-600 shrink-0" />
                </button>
              )}

              {/* ONGLET 1 : POINTAGE — ZONE DU POUCE CENTRÉE & VIVANTE */}
              {activeTab === 'pointage' && (
                <div className="min-h-full flex flex-col justify-between gap-3 animate-fadeIn">
                  {/* PARTIE HAUTE : CONTEXTE RAPIDE + TIMELINE 4 TEMPS */}
                  <div className="space-y-2.5">
                    {/* Bandeau Horloge + Géofence compact */}
                    <div className="bg-gradient-to-r from-[#1D4ED8] via-[#2563EB] to-[#3B82F6] rounded-3xl px-4 py-3 text-white shadow-md shadow-blue-500/20 flex items-center justify-between gap-2">
                      <div>
                        <span className="text-[9px] uppercase tracking-wider text-blue-100 font-bold block">
                          Horloge Satellite • {effectiveSchedule.siteLabel}
                        </span>
                        <span className="font-mono font-black text-xl tracking-tight leading-tight block">
                          {nowClock}
                        </span>
                      </div>
                      <div className="flex flex-col items-end gap-1 text-[9.5px] font-extrabold">
                        <span
                          className={`px-2.5 py-0.5 rounded-full flex items-center gap-1 ${
                            isInZone ? 'bg-emerald-500/30 text-emerald-50' : 'bg-rose-500/45 text-rose-50'
                          }`}
                        >
                          <MapPin className="w-3 h-3" />
                          {isInZone ? `Zone OK (${distanceMeters}m)` : `Hors zone (${distanceMeters}m)`}
                        </span>
                        <span className="px-2 py-0.5 rounded-full bg-white/15 text-blue-50 flex items-center gap-1">
                          <Wifi className="w-2.5 h-2.5" />
                          {wifiConnected ? 'Wi-Fi OK' : 'GPS seul'} • {progressPct}%
                        </span>
                      </div>
                    </div>

                    {effectiveSchedule.missionTitle && (
                      <div className="px-3 py-2 rounded-2xl bg-indigo-50 border border-indigo-200 text-indigo-900 flex items-center justify-between text-[11px]">
                        <span className="font-black">🎯 Mission du jour : {effectiveSchedule.missionTitle}</span>
                        <span className="font-mono text-[10px] font-bold">{effectiveSchedule.start}–{effectiveSchedule.end}</span>
                      </div>
                    )}

                    {/* Timeline Dynamique Adaptée à l'Emploi du Temps */}
                    <div className="bg-white border border-slate-200/90 rounded-3xl p-3 space-y-2 shadow-xs">
                      <div className="flex items-center justify-between px-0.5">
                        <span className="text-[11px] font-black text-slate-900 flex items-center gap-1.5">
                          <Clock className="w-3.5 h-3.5 text-[#1D4ED8]" />
                          Ma Journée en Direct ({effectiveSchedule.hasBreak ? '4 Temps' : (effectiveSchedule.trackArrival && effectiveSchedule.trackDeparture ? '2 Temps' : '1 Temps')})
                        </span>
                        <span className="text-[10px] font-bold text-slate-400">
                          {effectiveSchedule.start} – {effectiveSchedule.end}
                        </span>
                      </div>
                      {(() => {
                        const slots = [
                          ...(effectiveSchedule.trackArrival ? [{ label: 'Arrivée', val: dayTimeline.checkIn }] : []),
                          ...(effectiveSchedule.hasBreak
                            ? [
                                { label: 'Pause', val: dayTimeline.breakStart },
                                { label: 'Reprise', val: dayTimeline.breakEnd },
                              ]
                            : []),
                          ...(effectiveSchedule.trackDeparture || !effectiveSchedule.trackArrival
                            ? [{ label: 'Départ', val: dayTimeline.checkOut }]
                            : []),
                        ];
                        return (
                          <div
                            className={`grid gap-1.5 text-center ${
                              slots.length === 4 ? 'grid-cols-4' : slots.length === 2 ? 'grid-cols-2' : 'grid-cols-1'
                            }`}
                          >
                            {slots.map((slot) => (
                              <div
                                key={slot.label}
                                className={`py-2 px-1 rounded-2xl border transition ${
                                  slot.val
                                    ? 'bg-emerald-50/80 border-emerald-200 text-emerald-800'
                                    : 'bg-slate-50 border-slate-100 text-slate-400'
                                }`}
                              >
                                <span className="text-[8.5px] font-bold uppercase block">{slot.label}</span>
                                <span className="font-mono font-black text-xs mt-0.5 block">
                                  {slot.val || '--:--'}
                                </span>
                              </div>
                            ))}
                          </div>
                        );
                      })()}
                    </div>

                    {/* Raccourcis compacts */}
                    <div className="grid grid-cols-2 gap-2">
                      <button
                        type="button"
                        onClick={() => setShowJustifModal(true)}
                        className="px-3 py-2 rounded-2xl bg-white border border-slate-200 hover:border-blue-300 flex items-center gap-2 shadow-2xs cursor-pointer transition"
                      >
                        <span className="w-7 h-7 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center shrink-0">
                          <FileCheck2 className="w-3.5 h-3.5" />
                        </span>
                        <span className="text-left min-w-0">
                          <span className="font-extrabold text-[11px] text-slate-900 block leading-tight">Justifier</span>
                          <span className="text-[9.5px] text-slate-500 block truncate">Retard / Absence</span>
                        </span>
                      </button>

                      <button
                        type="button"
                        onClick={() => setShowColleagueModal(true)}
                        className="px-3 py-2 rounded-2xl bg-white border border-slate-200 hover:border-blue-300 flex items-center gap-2 shadow-2xs cursor-pointer transition"
                      >
                        <span className="w-7 h-7 rounded-xl bg-blue-50 text-[#1D4ED8] flex items-center justify-center shrink-0">
                          <Users className="w-3.5 h-3.5" />
                        </span>
                        <span className="text-left min-w-0">
                          <span className="font-extrabold text-[11px] text-slate-900 block leading-tight">Aider Collègue</span>
                          <span className="text-[9.5px] text-slate-500 block truncate">Pointage assisté</span>
                        </span>
                      </button>
                    </div>
                  </div>

                  {/* PARTIE BASSE — GRANDE ZONE DU POUCE CENTRÉE & VIVANTE */}
                  <div className="bg-white border border-slate-200/90 rounded-[32px] px-4 py-5 shadow-[0_12px_36px_rgba(29,78,216,0.08)] flex flex-col items-center text-center relative overflow-hidden">
                    <span
                      className={`text-[10px] font-black uppercase tracking-widest px-3 py-1 rounded-full mb-2 ${
                        !isInZone
                          ? 'bg-rose-50 text-rose-700 border border-rose-200'
                          : earlyCheckInStatus.locked
                            ? 'bg-amber-50 text-amber-700 border border-amber-200'
                            : workPhase === 'notArrived'
                              ? 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                              : workPhase === 'working'
                                ? 'bg-blue-50 text-[#1D4ED8] border border-blue-200'
                                : workPhase === 'onBreak'
                                  ? 'bg-indigo-50 text-indigo-700 border border-indigo-200'
                                  : 'bg-slate-100 text-slate-700 border border-slate-200'
                      }`}
                    >
                      {!isInZone
                        ? 'Rapprochez-vous du site'
                        : earlyCheckInStatus.locked
                          ? `Ouverture à ${earlyCheckInStatus.opensAt} (prévu ${effectiveSchedule.start})`
                          : workPhase === 'notArrived'
                            ? 'Prêt à démarrer'
                            : workPhase === 'working'
                              ? 'En poste actuellement'
                              : workPhase === 'onBreak'
                                ? 'Pause déjeuner en cours'
                                : 'Journée complétée'}
                    </span>

                    <h3 className="font-black text-base text-slate-900 tracking-tight">
                      {workPhase === 'notArrived'
                        ? (earlyCheckInStatus.locked
                            ? `Pointage bloqué avant ${earlyCheckInStatus.opensAt}`
                            : (effectiveSchedule.trackArrival ? 'Pointer mon Arrivée' : 'Pointer mon Départ'))
                        : workPhase === 'working' && effectiveSchedule.hasBreak && !dayTimeline.breakEnd
                          ? 'Départ Pause Déjeuner'
                          : workPhase === 'working'
                            ? 'Pointer mon Départ (Sortie)'
                            : workPhase === 'onBreak'
                              ? 'Reprise de Poste'
                              : 'Journée Terminée • Réinitialiser'}
                    </h3>

                    {/* GRAND CAPTEUR EMPREINTE VIVANT BLEU ROYAL DANS LA ZONE DU POUCE */}
                    <div className="relative my-3 flex items-center justify-center w-48 h-48">
                      {/* Onde radar externe pulsante bleue */}
                      <span
                        className={`absolute inset-0 rounded-full animate-ping opacity-25 ${
                          !isInZone
                            ? 'bg-rose-500'
                            : workPhase === 'completed'
                              ? 'bg-slate-400'
                              : 'bg-[#2563EB]'
                        }`}
                        style={{ animationDuration: '2.2s' }}
                      />
                      {/* Anneau intermédiaire bleu respirant */}
                      <span
                        className={`absolute inset-3 rounded-full animate-pulse border-2 ${
                          !isInZone
                            ? 'border-rose-300 bg-rose-50/80'
                            : workPhase === 'completed'
                              ? 'border-slate-300 bg-slate-100/80'
                              : 'border-[#60A5FA] bg-[#DBEAFE]/70'
                        }`}
                      />
                      {/* Bouton Empreinte Tactile Géant Bleu Watillo */}
                      <button
                        type="button"
                        onClick={handleSimulatePunch}
                        aria-label="Poser le pouce pour pointer"
                        className={`relative z-10 w-36 h-36 rounded-full flex flex-col items-center justify-center transition-all duration-200 hover:scale-105 active:scale-90 cursor-pointer border-4 shadow-2xl ${
                          !isInZone
                            ? 'bg-gradient-to-br from-rose-50 to-rose-100 border-rose-500 text-rose-600 shadow-rose-500/25'
                            : earlyCheckInStatus.locked
                              ? 'bg-gradient-to-br from-amber-50 to-amber-100 border-amber-500 text-amber-700 shadow-amber-500/25'
                              : workPhase === 'completed'
                                ? 'bg-gradient-to-br from-slate-100 to-slate-200 border-slate-500 text-slate-600 shadow-slate-500/20'
                                : 'bg-gradient-to-br from-[#EFF6FF] via-[#DBEAFE] to-[#BFDBFE] border-[#1D4ED8] text-[#1D4ED8] shadow-[0_14px_34px_rgba(29,78,216,0.32)]'
                        }`}
                      >
                        <WatilloLogo className="w-20 h-20 drop-shadow-xs" color="currentColor" accentColor={!isInZone ? '#BE123C' : earlyCheckInStatus.locked ? '#D97706' : '#10B981'} />
                        <span className="text-[9.5px] font-black uppercase tracking-widest mt-0.5">
                          {!isInZone
                            ? 'Hors Zone'
                            : earlyCheckInStatus.locked
                              ? `Dès ${earlyCheckInStatus.opensAt}`
                              : workPhase === 'notArrived'
                              ? 'Pointer'
                              : workPhase === 'working' && effectiveSchedule.hasBreak && !dayTimeline.breakEnd
                                ? 'Pause'
                                : workPhase === 'working'
                                  ? 'Sortie'
                                  : workPhase === 'onBreak'
                                    ? 'Reprise'
                                    : 'Terminé'}
                        </span>
                      </button>
                    </div>

                    <p className="text-[11px] font-bold text-slate-500">
                      Posez votre pouce sur l&apos;empreinte pour valider
                    </p>

                    {workPhase !== 'notArrived' && !dayTimeline.checkOut && (
                      <button
                        type="button"
                        onClick={handleCloseDay}
                        className="mt-2.5 px-4 py-1.5 rounded-full bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 text-[10.5px] font-extrabold cursor-pointer transition"
                      >
                        Clôturer ma journée (Sortie définitive)
                      </button>
                    )}
                  </div>
                </div>
              )}

              {/* ONGLET 2 : ACTIVITÉ */}
              {activeTab === 'activite' && (
                <div className="space-y-3 animate-fadeIn">
                  <div className="grid grid-cols-3 gap-2 text-center">
                    <div className="bg-white border border-slate-200 rounded-2xl p-3">
                      <span className="text-[9px] font-bold text-slate-400 uppercase block">Pointages</span>
                      <span className="font-black text-base text-emerald-600">{empPunches.length}</span>
                    </div>
                    <div className="bg-white border border-slate-200 rounded-2xl p-3">
                      <span className="text-[9px] font-bold text-slate-400 uppercase block">Mode</span>
                      <span className="font-black text-xs text-[#1D4ED8]">{liveSyncMode ? 'Live Cloud' : 'Simulateur'}</span>
                    </div>
                    <div className="bg-white border border-slate-200 rounded-2xl p-3">
                      <span className="text-[9px] font-bold text-slate-400 uppercase block">Justifs</span>
                      <span className="font-black text-base text-amber-600">{empJustifications.length}</span>
                    </div>
                  </div>

                  <div className="bg-white border border-slate-200 rounded-3xl p-3.5 space-y-2 shadow-xs">
                    <span className="font-black text-xs text-slate-900 block">
                      Derniers Pointages Certifiés ({empPunches.length})
                    </span>
                    {empPunches.length === 0 ? (
                      <p className="text-[11px] text-slate-400 py-4 text-center">
                        Aucun pointage enregistré récemment sur ce compte.
                      </p>
                    ) : (
                      <div className="space-y-1.5">
                        {empPunches.slice(0, 6).map((p) => (
                          <div
                            key={p.id}
                            className="p-2.5 rounded-2xl bg-slate-50 border border-slate-100 flex items-center justify-between text-[11px]"
                          >
                            <div>
                              <span className="font-extrabold text-slate-800 block">{p.punch_type}</span>
                              <span className="text-[10px] text-slate-500">
                                {new Date(p.recorded_at_utc).toLocaleString('fr-FR', {
                                  day: '2-digit',
                                  month: '2-digit',
                                  hour: '2-digit',
                                  minute: '2-digit'
                                })}
                              </span>
                            </div>
                            <span className="px-2 py-0.5 rounded-full bg-emerald-50 text-emerald-700 font-bold text-[10px]">
                              {p.distance_to_site_meters ?? 0}m
                            </span>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>

                  {/* Historique des justifications envoyées directement intégré à Activité */}
                  <div className="bg-white border border-slate-200 rounded-3xl p-3.5 space-y-2 shadow-xs">
                    <div className="flex items-center justify-between">
                      <span className="font-black text-xs text-slate-900">
                        Mes Justificatifs Envoyés ({empJustifications.length})
                      </span>
                      <button
                        type="button"
                        onClick={() => setShowJustifModal(true)}
                        className="px-2.5 py-1 rounded-xl bg-blue-50 text-[#1D4ED8] font-bold text-[10px] cursor-pointer"
                      >
                        + Justifier
                      </button>
                    </div>
                    {empJustifications.length === 0 ? (
                      <p className="text-[11px] text-slate-400 py-2 text-center">
                        Aucun justificatif envoyé récemment.
                      </p>
                    ) : (
                      <div className="space-y-1.5">
                        {empJustifications.slice(0, 5).map((j) => (
                          <div
                            key={j.id}
                            className="p-2.5 rounded-2xl bg-slate-50 border border-slate-100 space-y-1"
                          >
                            <div className="flex items-center justify-between gap-2 text-[10px]">
                              <span className="text-slate-400 font-mono">
                                {new Date(j.created_at).toLocaleDateString('fr-FR')}
                              </span>
                              <span
                                className={`px-2 py-0.5 rounded-full text-[9px] font-extrabold ${
                                  j.status === 'APPROVED'
                                    ? 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                                    : j.status === 'REJECTED'
                                      ? 'bg-rose-50 text-rose-700 border border-rose-200'
                                      : 'bg-amber-50 text-amber-700 border border-amber-200'
                                }`}
                              >
                                {j.status === 'APPROVED'
                                  ? 'Approuvé'
                                  : j.status === 'REJECTED'
                                    ? 'Refusé'
                                    : 'Transmis'}
                              </span>
                            </div>
                            <p className="text-[11px] font-semibold text-slate-800">{j.reason_text}</p>
                            {j.review_notes && (
                              <p className="text-[10px] font-bold text-[#1D4ED8]">Note RH : {j.review_notes}</p>
                            )}
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                </div>
              )}

              {/* ONGLET 2B : CLASSEMENT & CARTE DE PONCTUALITÉ VIP (v1.2.4) */}
              {activeTab === 'classement' && (() => {
                const selfEntry = leaderboardItems.find((e: any) => e.employee_id === currentEmp.id) || leaderboardItems[0];
                const score = selfEntry?.score ?? 98;
                const rank = selfEntry?.rank ?? 1;
                const tierLabel = score >= 95 ? 'BLACK EDITION VIP' : score >= 85 ? 'PLATINUM' : 'ÉMERAUDE';
                return (
                  <div className="space-y-3 animate-fadeIn">
                    <div className="rounded-3xl p-4 border-2 border-amber-400/70 bg-gradient-to-br from-[#0B1224] via-[#151F3A] to-[#262014] text-white shadow-xl space-y-3">
                      <div className="flex items-center justify-between gap-2">
                        <span className="px-2.5 py-0.5 rounded-full bg-amber-500/20 border border-amber-400/50 text-amber-300 text-[9.5px] font-black tracking-wider">
                          {tierLabel}
                        </span>
                        <div className="flex items-center gap-1.5">
                          <span className="px-2.5 py-0.5 rounded-xl bg-white/10 border border-amber-400/50 text-xs font-black">
                            🏆 {score} / 100
                          </span>
                          <button
                            type="button"
                            onClick={() => setShowBaremeModal((v) => !v)}
                            className="w-6 h-6 rounded-full bg-white/15 hover:bg-amber-400 hover:text-slate-950 text-amber-300 flex items-center justify-center cursor-pointer transition"
                            title="Comprendre le barème"
                          >
                            <Info className="w-3.5 h-3.5" />
                          </button>
                        </div>
                      </div>
                      <div className="flex items-center justify-between gap-2">
                        <div className="min-w-0">
                          <span className="text-[9px] uppercase tracking-widest text-slate-400 font-bold block">
                            Carte de Ponctualité
                          </span>
                          <p className="text-sm font-black truncate">{selfEntry?.full_name || currentEmp.full_name}</p>
                          <p className="text-[10px] text-amber-300 font-semibold">
                            {selfEntry?.status_label || 'Irréprochable • Période active'}
                          </p>
                        </div>
                        <span className="px-2.5 py-1 rounded-xl bg-emerald-500/20 text-emerald-300 text-xs font-black shrink-0">
                          #{rank}
                        </span>
                      </div>
                      {showBaremeModal && (
                        <div className="p-2.5 rounded-2xl bg-black/50 border border-amber-400/30 text-[10px] text-slate-200 space-y-1">
                          <p className="font-black text-amber-300">Barème officiel sur 100 trophées :</p>
                          <p>Arrivée avant l&apos;heure = 100 % • Tolérance = 80 % • Retard = malus proportionnel • Congés/missions approuvés = 0 pénalité.</p>
                        </div>
                      )}
                    </div>

                    <div className="bg-white border border-slate-200 rounded-3xl p-3.5 space-y-2 shadow-xs">
                      <span className="font-black text-xs text-slate-900 flex items-center gap-1.5">
                        <Trophy className="w-4 h-4 text-amber-500" />
                        <span>Top Ponctualité Équipe</span>
                      </span>
                      {(leaderboardItems.length > 0
                        ? leaderboardItems.slice(0, 5)
                        : [
                            { rank: 1, full_name: currentEmp.full_name, score: 98 },
                            { rank: 2, full_name: 'Koffi S.', score: 94 },
                            { rank: 3, full_name: 'Aminata K.', score: 91 },
                          ]
                      ).map((row: any, i: number) => (
                        <div
                          key={row.employee_id || i}
                          className="p-2.5 rounded-2xl bg-slate-50 border border-slate-100 flex items-center justify-between text-[11px]"
                        >
                          <div className="flex items-center gap-2 min-w-0">
                            <span className="font-black text-[#1D4ED8] w-5">#{row.rank || i + 1}</span>
                            <span className="font-bold text-slate-800 truncate">{row.full_name}</span>
                          </div>
                          <span className="font-black text-emerald-700 shrink-0">{row.score} / 100</span>
                        </div>
                      ))}
                    </div>
                  </div>
                );
              })()}

              {/* ONGLET 3 : PROFIL & SÉCURITÉ BIOMÉTRIQUE LIVE */}
              {activeTab === 'profil' && (
                <div className="space-y-3 animate-fadeIn">
                  <div className="bg-white border border-slate-200 rounded-3xl p-4 space-y-3 shadow-xs">
                    <div className="flex items-center gap-3">
                      <div className="relative">
                        <div className="w-14 h-14 rounded-2xl bg-[#1D4ED8] text-white font-black flex items-center justify-center text-base shadow-sm">
                          {initials}
                        </div>
                        <button
                          type="button"
                          onClick={() =>
                            showToast(
                              '📸 Caméra Live uniquement (galerie bloquée) : photo affichée localement, vecteur biométrique seul envoyé au cloud !'
                            )
                          }
                          title="Prendre ma photo de profil en direct"
                          className="absolute -bottom-1.5 -right-1.5 w-6 h-6 rounded-full bg-emerald-600 text-white border-2 border-white flex items-center justify-center shadow cursor-pointer"
                        >
                          <Camera className="w-3 h-3" />
                        </button>
                      </div>
                      <div className="min-w-0 flex-1">
                        <span className="font-black text-sm text-slate-900 block truncate">
                          {currentEmp.full_name}
                        </span>
                        <span className="text-[11px] text-slate-500 block">
                          {currentEmp.employee_matricule || 'SANS MATRICULE'} • {orgName}
                        </span>
                        <button
                          type="button"
                          onClick={() =>
                            showToast(
                              '📸 Caméra Live uniquement : indispensable pour activer l’assistance collègue Face ID.'
                            )
                          }
                          className="mt-1 text-[10px] font-extrabold text-[#1D4ED8] hover:underline cursor-pointer flex items-center gap-1"
                        >
                          <Camera className="w-3 h-3" />
                          <span>Capturer ma photo de profil en direct</span>
                        </button>
                      </div>
                    </div>

                    <div className="p-2.5 rounded-2xl bg-blue-50/70 border border-blue-200 text-[10.5px] text-slate-700 leading-snug">
                      <strong className="text-[#1D4ED8]">Confidentialité Face ID :</strong> Photo prise{' '}
                      <strong>en direct uniquement</strong> (aucun import galerie). La photo reste sur votre téléphone ; seule l&apos;empreinte mathématique faciale est sauvegardée pour authentifier le dépannage entre collègues.
                    </div>

                    <div className="grid grid-cols-2 gap-2 text-[11px]">
                      <div className="p-2.5 rounded-2xl bg-slate-50 border border-slate-100">
                        <span className="text-[9px] text-slate-400 font-bold uppercase block">Smartphone Lié</span>
                        <span className="font-bold text-slate-800 truncate block">
                          {currentEmp.device_model || 'Android Sécurisé'}
                        </span>
                      </div>
                      <div className="p-2.5 rounded-2xl bg-slate-50 border border-slate-100">
                        <span className="text-[9px] text-slate-400 font-bold uppercase block">Biométrie Face</span>
                        <span className="font-bold text-emerald-700 block">
                          {currentEmp.face_update_count || 0}/2 captures live
                        </span>
                      </div>
                    </div>
                  </div>

                  {/* Jours fériés entreprise synchronisés */}
                  <div className="bg-white border border-slate-200 rounded-3xl p-4 space-y-2 shadow-xs">
                    <span className="font-black text-xs text-slate-900 flex items-center gap-1.5">
                      <CalendarDays className="w-4 h-4 text-[#1D4ED8]" />
                      Jours Fériés & Exemptions ({holidays.length})
                    </span>
                    {holidays.length === 0 ? (
                      <p className="text-[11px] text-slate-500">Aucun jour férié configuré prochainement.</p>
                    ) : (
                      <div className="space-y-1">
                        {holidays.slice(0, 4).map((h: any) => (
                          <div
                            key={h.id || h.date}
                            className="flex items-center justify-between text-[11px] bg-slate-50 px-2.5 py-1.5 rounded-xl"
                          >
                            <span className="font-bold text-slate-800">{h.name}</span>
                            <span className="font-mono text-slate-500 text-[10px]">{h.date}</span>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>

                  <a
                    href="/apk/watillo-employe.apk"
                    download="watillo-employe.apk"
                    className="w-full py-2.5 rounded-2xl bg-emerald-600 hover:bg-emerald-700 text-white font-extrabold text-xs flex items-center justify-center gap-1.5 shadow-sm transition"
                  >
                    <Smartphone className="w-3.5 h-3.5" />
                    <span>Télécharger App Android Watillo (.APK)</span>
                  </a>

                  <button
                    type="button"
                    onClick={() => setScreenMode('enrollment')}
                    className="w-full py-2.5 rounded-2xl bg-slate-100 hover:bg-slate-200 text-slate-700 font-bold text-xs flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    <LogOut className="w-3.5 h-3.5" />
                    <span>Tester Écran Connexion / Enrôlement</span>
                  </button>
                </div>
              )}
            </div>

            {/* BARRE DE NAVIGATION FLOTTANTE BLEUE UNIE À 4 ONGLETS (POINTAGE • ACTIVITÉ • CLASSEMENT • PROFIL) */}
            <div className="px-3 pt-1.5 pb-2 bg-[#F8FAFC] shrink-0 z-30">
              <div className="bg-[#1D4ED8] border-2 border-[#60A5FA]/70 rounded-[26px] px-2 py-1.5 flex items-center justify-between gap-1 shadow-[0_10px_28px_rgba(29,78,216,0.35)]">
                {([
                  { id: 'pointage', label: 'Pointage', Icon: Fingerprint, badge: 0 },
                  { id: 'activite', label: 'Activité', Icon: Activity, badge: 0 },
                  { id: 'classement', label: 'Classement', Icon: Trophy, badge: 0 },
                  { id: 'profil', label: 'Profil', Icon: User, badge: 0 }
                ] as const).map(({ id, label, Icon, badge }) => {
                  const isActive = activeTab === id;
                  return (
                    <button
                      key={id}
                      type="button"
                      onClick={() => setActiveTab(id)}
                      className={`flex-1 min-w-0 flex flex-col items-center py-1.5 px-1.5 rounded-2xl cursor-pointer relative transition-all duration-300 active:scale-90 ${
                        isActive
                          ? 'bg-white text-[#1D4ED8] shadow-[0_4px_12px_rgba(15,23,42,0.18)] -translate-y-0.5'
                          : 'text-white/85 hover:text-white hover:bg-white/10'
                      }`}
                    >
                      <Icon className="w-4 h-4 shrink-0" />
                      <span className="text-[9.5px] font-extrabold mt-0.5 truncate">{label}</span>
                      {badge > 0 && (
                        <span className="absolute top-1 right-2 bg-amber-400 text-slate-950 font-black text-[8px] px-1 rounded-full">
                          {badge}
                        </span>
                      )}
                    </button>
                  );
                })}
              </div>
            </div>
          </>
        )}

        {/* MODALE JUSTIFICATION */}
        {showJustifModal && (
          <div className="absolute inset-0 z-50 bg-slate-950/60 backdrop-blur-xs flex items-end">
            <form
              onSubmit={handleCreateDemoJustif}
              className="bg-white w-full rounded-t-[28px] p-4 space-y-3 shadow-2xl"
            >
              <div className="flex items-center justify-between">
                <span className="font-black text-xs text-slate-900">Justifier un Retard / Absence</span>
                <button
                  type="button"
                  onClick={() => setShowJustifModal(false)}
                  className="w-7 h-7 rounded-xl bg-slate-100 flex items-center justify-center cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
              <select
                value={justifCategory}
                onChange={(e) => setJustifCategory(e.target.value)}
                className="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs font-bold"
              >
                <option>Transport / Embouteillage</option>
                <option>Rendez-vous Médical</option>
                <option>Mission Externe</option>
                <option>Autre Motif</option>
              </select>
              <textarea
                rows={3}
                value={justifText}
                onChange={(e) => setJustifText(e.target.value)}
                placeholder="Expliquez brièvement le motif à votre responsable..."
                className="w-full bg-slate-50 border border-slate-200 rounded-xl p-2.5 text-xs"
              />
              <button
                type="submit"
                className="w-full py-2.5 bg-[#1D4ED8] text-white font-extrabold text-xs rounded-xl cursor-pointer"
              >
                Envoyer pour Arbitrage Gérant
              </button>
            </form>
          </div>
        )}

        {/* MODALE AIDE COLLÈGUE */}
        {showColleagueModal && (
          <div className="absolute inset-0 z-50 bg-slate-950/60 backdrop-blur-xs flex items-end">
            <div className="bg-white w-full rounded-t-[28px] p-4 space-y-3 shadow-2xl">
              <div className="flex items-center justify-between">
                <span className="font-black text-xs text-slate-900">Assistance Collègue (Selfie Vérifié)</span>
                <button
                  type="button"
                  onClick={() => setShowColleagueModal(false)}
                  className="w-7 h-7 rounded-xl bg-slate-100 flex items-center justify-center cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
              <p className="text-[11px] text-slate-500">
                Permet d&apos;aider un collaborateur dont le téléphone est déchargé en capturant sa vérification faciale.
              </p>
              <div className="space-y-1.5 max-h-48 overflow-y-auto">
                {employees.slice(0, 5).map((col) => (
                  <button
                    key={col.id}
                    type="button"
                    onClick={() => {
                      setShowColleagueModal(false);
                      showToast(`📸 Assistance simulée prête pour ${col.full_name}`);
                    }}
                    className="w-full p-2.5 rounded-2xl bg-slate-50 hover:bg-blue-50 border border-slate-100 flex items-center justify-between text-xs font-bold cursor-pointer"
                  >
                    <span>{col.full_name}</span>
                    <ChevronRight className="w-4 h-4 text-slate-400" />
                  </button>
                ))}
              </div>
            </div>
          </div>
        )}

        {/* MODALE CENTRE ANNONCES DIRECTION (FCM) */}
        {showAnnouncementsModal && (
          <div className="absolute inset-0 z-50 bg-slate-950/60 backdrop-blur-xs flex items-end">
            <div className="bg-white w-full rounded-t-[28px] p-4 space-y-3 shadow-2xl">
              <div className="flex items-center justify-between">
                <span className="font-black text-xs text-slate-900 flex items-center gap-1.5">
                  <Bell className="w-4 h-4 text-[#1D4ED8]" />
                  Annonces de la Direction (FCM Push)
                </span>
                <button
                  type="button"
                  onClick={() => setShowAnnouncementsModal(false)}
                  className="w-7 h-7 rounded-xl bg-slate-100 flex items-center justify-center cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
              {latestBroadcast ? (
                <div className="p-3 rounded-2xl bg-blue-50 border border-blue-200 space-y-1">
                  <span className="text-[10px] font-extrabold text-[#1D4ED8] block">
                    De : {latestBroadcast.sender || 'Direction'}
                  </span>
                  <p className="text-xs font-semibold text-slate-800">{latestBroadcast.message}</p>
                </div>
              ) : (
                <p className="text-[11px] text-slate-500 py-3 text-center">
                  Aucune annonce active pour le moment. Les messages push envoyés par le Gérant apparaîtront ici même téléphone verrouillé.
                </p>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
