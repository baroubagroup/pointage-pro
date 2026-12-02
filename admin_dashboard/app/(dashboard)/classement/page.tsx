'use client';

import { useState, useEffect, useCallback } from 'react';
import { Header } from '@/components/header';
import { createClient } from '@/lib/supabase/client';
import {
  Trophy,
  Lock,
  Unlock,
  Coffee,
  LogOut,
  RefreshCw,
  Building2,
  Info,
  X,
  Crown,
  Zap,
  CheckCircle2,
  AlertTriangle,
  Calendar,
  Palmtree,
  Target,
  Timer,
  CreditCard,
} from 'lucide-react';

type Period = 'week' | 'month' | 'year' | 'custom';
type GradeFilter = 'ALL' | 'Irréprochable' | 'Exemplaire' | 'Régulier' | 'Hors cadence';

export default function ClassementPage() {
  const [orgId, setOrgId] = useState<string>('');
  const [secConfig, setSecConfig] = useState<Record<string, any>>({});
  const [sites, setSites] = useState<any[]>([]);
  const [rankings, setRankings] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [toast, setToast] = useState<string | null>(null);

  const [period, setPeriod] = useState<Period>('month');
  const [customStart, setCustomStart] = useState(() => new Date(Date.now() - 7 * 86400000).toISOString().slice(0, 10));
  const [customEnd, setCustomEnd] = useState(() => new Date().toISOString().slice(0, 10));
  const [siteFilter, setSiteFilter] = useState<string>('ALL');
  const [gradeFilter, setGradeFilter] = useState<GradeFilter>('ALL');
  const [showBaremeModal, setShowBaremeModal] = useState(false);

  const enabled = secConfig.leaderboard_enabled !== false;
  const trackBreaks = secConfig.leaderboard_track_breaks === true;
  const trackDeparture = secConfig.leaderboard_track_departure === true;

  const showToast = (msg: string) => {
    setToast(msg);
    setTimeout(() => setToast(null), 3200);
  };

  const loadData = useCallback(async (overrideOrgId?: string) => {
    setLoading(true);
    try {
      const supabase = createClient();
      const targetOrg =
        overrideOrgId ||
        orgId ||
        (typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') || '' : '');
      if (!targetOrg) {
        setLoading(false);
        return;
      }
      if (!orgId) setOrgId(targetOrg);

      const [orgRes, siteRes, lbResp] = await Promise.all([
        supabase.from('pointage_organizations').select('security_config').eq('id', targetOrg).maybeSingle(),
        supabase.from('pointage_establishments').select('id, name').eq('org_id', targetOrg).order('name'),
        fetch(
          `/api/leaderboard?org_id=${encodeURIComponent(targetOrg)}&period=${encodeURIComponent(period)}&site_id=${encodeURIComponent(siteFilter)}&start=${encodeURIComponent(customStart)}&end=${encodeURIComponent(customEnd)}`,
          { cache: 'no-store' }
        ).then((r) => r.json()),
      ]);

      if (orgRes.data?.security_config) {
        setSecConfig(orgRes.data.security_config as Record<string, any>);
      }
      if (siteRes.data) setSites(siteRes.data);
      if (lbResp?.success) {
        setRankings(Array.isArray(lbResp.rankings) ? lbResp.rankings : []);
      }
    } catch (e) {
      console.error('Erreur chargement classement:', e);
    } finally {
      setLoading(false);
    }
  }, [orgId, period, siteFilter, customStart, customEnd]);

  useEffect(() => {
    const id = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') || '' : '';
    if (id) {
      setOrgId(id);
      loadData(id);
    } else {
      setLoading(false);
    }
  }, [period, siteFilter, loadData]);

  useEffect(() => {
    const supabase = createClient();
    const channel = supabase
      .channel('realtime_classement_page')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'pointage_logs' }, () => loadData())
      .on('postgres_changes', { event: '*', schema: 'public', table: 'pointage_organizations' }, () => loadData())
      .subscribe();
    return () => {
      supabase.removeChannel(channel);
    };
  }, [loadData]);

  const updateCriteria = async (patch: Record<string, boolean>) => {
    if (!orgId || saving) return;
    setSaving(true);
    const nextCfg = { ...secConfig, ...patch };
    setSecConfig(nextCfg);
    try {
      const supabase = createClient();
      const { error } = await supabase
        .from('pointage_organizations')
        .update({ security_config: nextCfg })
        .eq('id', orgId);
      if (error) throw error;
      showToast('Critères mis à jour et classement recalculé !');
      await loadData(orgId);
    } catch (err: any) {
      showToast(`Erreur : ${err?.message || 'Échec mise à jour'}`);
    } finally {
      setSaving(false);
    }
  };

  const filtered = gradeFilter === 'ALL' ? rankings : rankings.filter((r) => r.league === gradeFilter);
  const gradeCounts = {
    ALL: rankings.length,
    'Irréprochable': rankings.filter((r) => r.league === 'Irréprochable').length,
    'Exemplaire': rankings.filter((r) => r.league === 'Exemplaire').length,
    'Régulier': rankings.filter((r) => r.league === 'Régulier').length,
    'Hors cadence': rankings.filter((r) => r.league === 'Hors cadence').length,
  };

  const gradeBadge = (g: string) => {
    switch (g) {
      case 'Irréprochable':
        return {
          label: 'Irréprochable',
          cls: 'bg-amber-100 text-amber-800 border-amber-300',
          icon: <Crown className="w-3.5 h-3.5 text-amber-600" />,
        };
      case 'Exemplaire':
        return {
          label: 'Exemplaire',
          cls: 'bg-sky-100 text-sky-800 border-sky-300',
          icon: <Zap className="w-3.5 h-3.5 text-sky-600" />,
        };
      case 'Régulier':
        return {
          label: 'Régulier',
          cls: 'bg-emerald-100 text-emerald-800 border-emerald-300',
          icon: <CheckCircle2 className="w-3.5 h-3.5 text-emerald-600" />,
        };
      default:
        return {
          label: 'Hors cadence',
          cls: 'bg-rose-100 text-rose-800 border-rose-300',
          icon: <AlertTriangle className="w-3.5 h-3.5 text-rose-600" />,
        };
    }
  };

  return (
    <div className="space-y-6">
      <Header
        title="Classement & Discipline d'Équipe"
        subtitle="Algorithme dynamique sur 100 trophées (malus illimité, tolérance différenciée, congés exclus)"
        actionButton={
          <button
            onClick={() => loadData()}
            disabled={loading}
            className="p-2 text-slate-600 hover:text-slate-900 bg-white border border-slate-200 rounded-xl shadow-sm transition cursor-pointer"
            title="Recalculer maintenant"
          >
            <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
          </button>
        }
      />

      {toast && (
        <div className="px-4 py-3 rounded-2xl bg-slate-900 text-white text-xs font-bold shadow-lg border border-slate-700">
          {toast}
        </div>
      )}

      {/* Console de contrôle Gérant */}
      <div className="bg-gradient-to-br from-slate-900 via-slate-900 to-blue-950 text-white rounded-3xl p-6 border border-slate-800 shadow-lg space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="flex items-center gap-3">
            <div className="w-11 h-11 rounded-2xl bg-amber-500/20 border border-amber-400/40 flex items-center justify-center">
              <Trophy className="w-6 h-6 text-amber-400" />
            </div>
            <div>
              <div className="text-[11px] font-black uppercase tracking-widest text-amber-400">Console Classement Gérant</div>
              <h2 className="text-base font-black">
                Critères actifs : Arrivée{trackBreaks ? ' + Pauses' : ''}{trackDeparture ? ' + Départ soir' : ''}
              </h2>
            </div>
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => setShowBaremeModal(true)}
              className="inline-flex items-center gap-1.5 px-3 py-2 rounded-2xl text-xs font-extrabold bg-white/10 hover:bg-white/20 text-white border border-white/20 transition cursor-pointer"
              title="Voir le barème complet"
            >
              <Info className="w-4 h-4 text-sky-300" />
              <span>Barème</span>
            </button>
            <button
              type="button"
              disabled={saving}
              onClick={() => updateCriteria({ leaderboard_enabled: !enabled })}
              className={`inline-flex items-center gap-2 px-4 py-2.5 rounded-2xl text-xs font-black border transition cursor-pointer ${
                enabled
                  ? 'bg-emerald-500/20 text-emerald-300 border-emerald-400/50 hover:bg-emerald-500/30'
                  : 'bg-rose-500/20 text-rose-300 border-rose-400/50 hover:bg-rose-500/30'
              }`}
            >
              {enabled ? <Unlock className="w-4 h-4" /> : <Lock className="w-4 h-4" />}
              <span>{enabled ? 'Ouvert côté employés (Cliquer pour verrouiller)' : 'Verrouillé côté employés (Gros cadenas)'}</span>
            </button>
          </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-3 text-xs">
          <div className="p-3.5 rounded-2xl bg-white/5 border border-white/10 flex items-center justify-between">
            <div>
              <div className="font-black text-white">✓ Heure d&apos;arrivée (Socle)</div>
              <div className="text-[11px] text-slate-300">Avant heure = 100% • Tolérance = 80% • Retard = malus</div>
            </div>
            <span className="px-2 py-1 rounded-lg bg-blue-500/20 text-blue-300 font-black text-[10px]">ACTIF</span>
          </div>

          <button
            type="button"
            disabled={saving}
            onClick={() => updateCriteria({ leaderboard_track_breaks: !trackBreaks })}
            className={`p-3.5 rounded-2xl border flex items-center justify-between text-left transition cursor-pointer ${
              trackBreaks ? 'bg-sky-500/15 border-sky-400/50' : 'bg-white/5 border-white/10 hover:bg-white/10'
            }`}
          >
            <div className="flex items-center gap-2.5">
              <Coffee className={`w-4 h-4 ${trackBreaks ? 'text-sky-300' : 'text-slate-400'}`} />
              <div>
                <div className="font-black">Respect des pauses</div>
                <div className="text-[11px] text-slate-300">Plannings fractionnés</div>
              </div>
            </div>
            <span className={`px-2 py-1 rounded-lg text-[10px] font-black ${trackBreaks ? 'bg-sky-500 text-white' : 'bg-slate-800 text-slate-400'}`}>
              {trackBreaks ? 'ON' : 'OFF'}
            </span>
          </button>

          <button
            type="button"
            disabled={saving}
            onClick={() => updateCriteria({ leaderboard_track_departure: !trackDeparture })}
            className={`p-3.5 rounded-2xl border flex items-center justify-between text-left transition cursor-pointer ${
              trackDeparture ? 'bg-sky-500/15 border-sky-400/50' : 'bg-white/5 border-white/10 hover:bg-white/10'
            }`}
          >
            <div className="flex items-center gap-2.5">
              <LogOut className={`w-4 h-4 ${trackDeparture ? 'text-sky-300' : 'text-slate-400'}`} />
              <div>
                <div className="font-black">Heure de départ (soir)</div>
                <div className="text-[11px] text-slate-300">Départs anticipés &amp; oublis</div>
              </div>
            </div>
            <span className={`px-2 py-1 rounded-lg text-[10px] font-black ${trackDeparture ? 'bg-sky-500 text-white' : 'bg-slate-800 text-slate-400'}`}>
              {trackDeparture ? 'ON' : 'OFF'}
            </span>
          </button>
        </div>
      </div>

      {/* Barre de filtres Période + Site + Grade */}
      <div className="bg-white rounded-2xl p-4 border border-slate-200/80 shadow-sm space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex flex-wrap items-center gap-1.5 text-xs font-bold">
            {(['week', 'month', 'year', 'custom'] as Period[]).map((p) => (
              <button
                key={p}
                onClick={() => setPeriod(p)}
                className={`px-3 py-1.5 rounded-xl border transition cursor-pointer inline-flex items-center gap-1.5 ${
                  period === p ? 'bg-blue-600 text-white border-blue-600' : 'bg-slate-50 text-slate-700 border-slate-200 hover:bg-slate-100'
                }`}
              >
                {p === 'custom' && <Calendar className="w-3.5 h-3.5" />}
                <span>{p === 'week' ? 'Cette semaine' : p === 'month' ? 'Ce mois' : p === 'year' ? 'Année' : 'Période'}</span>
              </button>
            ))}
            {period === 'custom' && (
              <div className="flex items-center gap-1.5 ml-2">
                <input type="date" value={customStart} onChange={(e) => setCustomStart(e.target.value)} className="px-2 py-1 rounded-lg border border-slate-200 text-xs" />
                <span>→</span>
                <input type="date" value={customEnd} onChange={(e) => setCustomEnd(e.target.value)} className="px-2 py-1 rounded-lg border border-slate-200 text-xs" />
                <button onClick={() => loadData()} className="px-2.5 py-1 rounded-lg bg-slate-900 text-white text-xs font-bold cursor-pointer">
                  OK
                </button>
              </div>
            )}
          </div>

          {sites.length > 0 && (
            <div className="flex items-center gap-2 text-xs">
              <Building2 className="w-4 h-4 text-slate-400" />
              <select
                value={siteFilter}
                onChange={(e) => setSiteFilter(e.target.value)}
                className="px-3 py-1.5 rounded-xl border border-slate-200 bg-slate-50 font-bold text-slate-800 cursor-pointer"
              >
                <option value="ALL">Tous les sites</option>
                {sites.map((s) => (
                  <option key={s.id} value={s.id}>{s.name}</option>
                ))}
              </select>
            </div>
          )}
        </div>

        <div className="flex flex-wrap items-center gap-1.5 text-xs font-extrabold pt-2 border-t border-slate-100">
          {(
            [
              ['ALL', 'Tous', 'bg-slate-900 text-white border-slate-900', null],
              ['Irréprochable', 'Irréprochable', 'bg-amber-600 text-white border-amber-600', 'crown'],
              ['Exemplaire', 'Exemplaire', 'bg-sky-600 text-white border-sky-600', 'zap'],
              ['Régulier', 'Régulier', 'bg-emerald-600 text-white border-emerald-600', 'check'],
              ['Hors cadence', 'Hors cadence', 'bg-rose-600 text-white border-rose-600', 'alert'],
            ] as const
          ).map(([key, label, activeCls, iconType]) => (
            <button
              key={key}
              onClick={() => setGradeFilter(key)}
              className={`px-3 py-1.5 rounded-xl border transition cursor-pointer inline-flex items-center gap-1.5 ${
                gradeFilter === key ? activeCls : 'bg-slate-50 text-slate-600 border-slate-200 hover:bg-slate-100'
              }`}
            >
              {iconType === 'crown' && <Crown className="w-3.5 h-3.5" />}
              {iconType === 'zap' && <Zap className="w-3.5 h-3.5" />}
              {iconType === 'check' && <CheckCircle2 className="w-3.5 h-3.5" />}
              {iconType === 'alert' && <AlertTriangle className="w-3.5 h-3.5" />}
              <span>{label} ({gradeCounts[key]})</span>
            </button>
          ))}
        </div>
      </div>

      {/* Tableau Classement */}
      <div className="bg-white rounded-2xl border border-slate-200/80 shadow-sm overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="bg-slate-50 border-b border-slate-200 text-slate-500 font-bold uppercase tracking-wider">
                <th className="py-3 px-4">Rang &amp; Évolution</th>
                <th className="py-3 px-4">Collaborateur</th>
                <th className="py-3 px-4">Ponctualité</th>
                <th className="py-3 px-4">Retards &amp; Congés</th>
                {trackDeparture && <th className="py-3 px-4">Départ soir</th>}
                {trackBreaks && <th className="py-3 px-4">Pauses</th>}
                <th className="py-3 px-4 text-right">Trophées / 100</th>
                <th className="py-3 px-4 text-right">Grade</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 text-slate-800">
              {filtered.length === 0 ? (
                <tr>
                  <td colSpan={8} className="py-12 text-center text-slate-400">
                    {loading ? 'Calcul du classement en cours...' : 'Aucun collaborateur dans cette catégorie.'}
                  </td>
                </tr>
              ) : (
                filtered.map((emp) => {
                  const g = gradeBadge(emp.league);
                  const d = Number(emp.rank_delta || 0);
                  return (
                    <tr key={emp.employee_id} className={emp.rank === 1 ? 'bg-amber-50/50' : 'hover:bg-slate-50/70'}>
                      <td className="py-3 px-4">
                        <div className="flex items-center gap-2">
                          <span className={`inline-flex items-center justify-center w-7 h-7 rounded-lg font-black ${emp.rank <= 3 ? 'bg-amber-100 text-amber-800' : 'bg-slate-100 text-slate-700'}`}>
                            #{emp.rank}
                          </span>
                          <span className={`px-1.5 py-0.5 rounded font-black text-[10px] ${d > 0 ? 'bg-emerald-100 text-emerald-700' : d < 0 ? 'bg-rose-100 text-rose-700' : 'bg-slate-100 text-slate-500'}`}>
                            {d > 0 ? `▲ +${d}` : d < 0 ? `▼ ${d}` : '='}
                          </span>
                        </div>
                      </td>
                      <td className="py-3 px-4">
                        <div className="font-bold text-slate-900">{emp.full_name}</div>
                        <div className="text-[11px] text-slate-400 font-mono">
                          {emp.matricule || '—'} {emp.avg_early_minutes > 0 ? `• +${emp.avg_early_minutes}m tôt` : ''}
                        </div>
                      </td>
                      <td className="py-3 px-4 font-extrabold text-emerald-700">
                        {emp.punctuality_rate}%
                        <div className="text-[10.5px] font-normal text-slate-400">
                          {emp.present_days}/{emp.expected_days} j prés.
                        </div>
                      </td>
                      <td className="py-3 px-4 text-slate-600">
                        <div>
                          {emp.late_count} ret. ({emp.late_minutes}m)
                          {emp.justified_late_count > 0 && <span className="text-blue-600 font-semibold"> • {emp.justified_late_count} exc.</span>}
                        </div>
                        <div className="text-[10.5px] text-slate-400 inline-flex items-center gap-1 flex-wrap">
                          <span>{emp.absence_hours}h abs.</span>
                          {emp.excused_leave_days > 0 && (
                            <span className="inline-flex items-center gap-1 text-sky-600 font-semibold">
                              • <Palmtree className="w-3 h-3" /> {emp.excused_leave_days}j congé
                            </span>
                          )}
                        </div>
                      </td>
                      {trackDeparture && (
                        <td className="py-3 px-4">
                          {(emp.missing_checkout_count || 0) + (emp.early_departure_count || 0) > 0 ? (
                            <span className="text-rose-600 font-bold">
                              {emp.early_departure_count} tôt • {emp.missing_checkout_count} oubli(s)
                            </span>
                          ) : (
                            <span className="text-emerald-600 font-bold">Conforme</span>
                          )}
                        </td>
                      )}
                      {trackBreaks && (
                        <td className="py-3 px-4">
                          {(emp.break_issue_count || 0) + (emp.missing_break_count || 0) > 0 ? (
                            <span className="text-amber-600 font-bold">
                              {(emp.break_issue_count || 0) + (emp.missing_break_count || 0)} irrég.
                            </span>
                          ) : (
                            <span className="text-emerald-600 font-bold">Conforme</span>
                          )}
                        </td>
                      )}
                      <td className="py-3 px-4 text-right">
                        <span className={`font-black text-sm ${emp.trophies < 0 ? 'text-rose-600' : 'text-slate-900'}`}>
                          {emp.trophies} / 100
                        </span>
                      </td>
                      <td className="py-3 px-4 text-right">
                        <span className={`inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full border text-[11px] font-black ${g.cls}`}>
                          {g.icon}
                          <span>{g.label}</span>
                        </span>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Modal Barème Raffiné */}
      {showBaremeModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-900/60 backdrop-blur-sm">
          <div className="bg-white rounded-3xl max-w-lg w-full p-6 shadow-2xl border border-slate-200 space-y-3 text-xs">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2.5">
                <div className="p-2 rounded-xl bg-blue-50 text-blue-600"><Info className="w-5 h-5" /></div>
                <div>
                  <h3 className="text-base font-black text-slate-900">Barème du Classement</h3>
                  <p className="text-[11px] text-slate-500">Algorithme objectif sur 100 trophées max</p>
                </div>
              </div>
              <button onClick={() => setShowBaremeModal(false)} className="p-1.5 rounded-xl text-slate-400 hover:text-slate-700 cursor-pointer">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-3 rounded-2xl bg-slate-50 border border-slate-200 space-y-1">
              <div className="font-black text-slate-900 flex items-center gap-1.5">
                <Target className="w-4 h-4 text-blue-600" />
                <span className="inline-flex items-center gap-1">Structure sur 100 <Trophy className="w-3.5 h-3.5 text-amber-500" /> (malus illimité)</span>
              </div>
              <p className="text-slate-600">85 pts sur la ponctualité aux créneaux suivis + 15 pts sur la présence. Les retards ou absences peuvent descendre sous 0.</p>
            </div>
            <div className="p-3 rounded-2xl bg-emerald-50 border border-emerald-200 space-y-1">
              <div className="font-black text-slate-900 flex items-center gap-1.5">
                <Timer className="w-4 h-4 text-emerald-600" />
                <span>3 Zones d&apos;arrivée le matin</span>
              </div>
              <p className="text-slate-700">Avant/à l&apos;heure = 100 % (+ départage des 100/100 par avance moyenne) • Tolérance = 80 % (0 retard RH) • Retard = 0 pt + malus par minute.</p>
            </div>
            <div className="p-3 rounded-2xl bg-sky-50 border border-sky-200 space-y-1">
              <div className="font-black text-slate-900 flex items-center gap-1.5">
                <Palmtree className="w-4 h-4 text-sky-600" />
                <span>Congés validés &amp; Intégrité</span>
              </div>
              <p className="text-slate-700">Les congés/permissions validés sont retirés des jours attendus. Les retards justifiés restent tracés.</p>
            </div>
            <div className="p-3 rounded-2xl bg-amber-50 border border-amber-200 space-y-1">
              <div className="font-black text-slate-900 flex items-center gap-1.5">
                <CreditCard className="w-4 h-4 text-amber-600" />
                <span>4 Cartes de Niveau</span>
              </div>
              <div className="text-slate-700 flex flex-wrap items-center gap-2 pt-0.5">
                <span className="inline-flex items-center gap-1 font-semibold"><Crown className="w-3.5 h-3.5 text-amber-600" /> Irréprochable (100 % &amp; 100)</span>
                <span className="inline-flex items-center gap-1 font-semibold"><Zap className="w-3.5 h-3.5 text-sky-600" /> Exemplaire (≥ 90 %)</span>
                <span className="inline-flex items-center gap-1 font-semibold"><CheckCircle2 className="w-3.5 h-3.5 text-emerald-600" /> Régulier (≥ 75 %)</span>
                <span className="inline-flex items-center gap-1 font-semibold"><AlertTriangle className="w-3.5 h-3.5 text-rose-600" /> Hors cadence (&lt; 75 %)</span>
              </div>
            </div>
            <button onClick={() => setShowBaremeModal(false)} className="w-full py-2.5 rounded-xl bg-blue-600 hover:bg-blue-700 text-white font-black cursor-pointer">
              J&apos;ai compris
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
