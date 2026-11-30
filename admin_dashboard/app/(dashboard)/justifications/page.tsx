'use client';

import { useState, useEffect, useCallback } from 'react';
import { Header } from '@/components/header';
import { createClient } from '@/lib/supabase/client';
import { ClipboardCheck, Check, X, Clock, MessageSquare, RefreshCw, Plus, Trash2, Calendar } from 'lucide-react';

interface Justification {
  id: string;
  name: string;
  role: string;
  date: string;
  type: string;
  delayMinutes: number;
  category: string;
  reason: string;
  status: 'PENDING' | 'APPROVED' | 'REJECTED';
}

export default function JustificationsPage() {
  const [items, setItems] = useState<Justification[]>([]);
  const [employees, setEmployees] = useState<any[]>([]);
  const [secConfig, setSecConfig] = useState<Record<string, any>>({});
  const [loading, setLoading] = useState(false);

  // Planification Congés & Permissions validés (exclus des absences du classement)
  const [showLeaveForm, setShowLeaveForm] = useState(false);
  const [leaveEmpId, setLeaveEmpId] = useState('');
  const [leaveCat, setLeaveCat] = useState('CONGE_ANNUEL');
  const [leaveStart, setLeaveStart] = useState(() => new Date().toISOString().slice(0, 10));
  const [leaveEnd, setLeaveEnd] = useState(() => new Date(Date.now() + 4 * 86400000).toISOString().slice(0, 10));
  const [leaveReason, setLeaveReason] = useState('');
  const [savingLeave, setSavingLeave] = useState(false);

  const approvedLeaves: any[] = Array.isArray(secConfig.approved_leaves)
    ? secConfig.approved_leaves.filter((l: any) => String(l?.status || 'APPROVED').toUpperCase() !== 'CANCELLED')
    : [];

  const fetchJustifications = useCallback(async () => {
    setLoading(true);
    try {
      const supabase = createClient();
      const activeOrgId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;

      let query = supabase
        .from('pointage_justifications')
        .select('*, pointage_employees(full_name, role)')
        .order('created_at', { ascending: false });

      if (activeOrgId) {
        query = query.eq('org_id', activeOrgId);
      }

      const [justifRes, empRes, orgRes] = await Promise.all([
        query,
        activeOrgId
          ? supabase.from('pointage_employees').select('id, full_name, role').eq('org_id', activeOrgId).eq('is_active', true).order('full_name')
          : Promise.resolve({ data: [] as any[] }),
        activeOrgId
          ? supabase.from('pointage_organizations').select('security_config').eq('id', activeOrgId).maybeSingle()
          : Promise.resolve({ data: null as any }),
      ]);

      const data = justifRes.data;
      if (data && data.length > 0) {
        const mapped: Justification[] = data.map((d: any) => ({
          id: d.id,
          name: d.pointage_employees?.full_name || 'Collaborateur',
          role: d.pointage_employees?.role || 'Employé',
          date: new Date(d.created_at).toLocaleDateString('fr-FR'),
          type: 'Retard / Absence',
          delayMinutes: 15,
          category: d.reason_category || 'Déclaration Mobile',
          reason: d.reason_text || 'Motif déclaré sur smartphone',
          status: d.status === 'APPROVED' ? 'APPROVED' : (d.status === 'REJECTED' ? 'REJECTED' : 'PENDING'),
        }));
        setItems(mapped);
      } else {
        setItems([]);
      }
      if (empRes.data && empRes.data.length > 0) {
        setEmployees(empRes.data);
        setLeaveEmpId((prev) => prev || empRes.data![0].id);
      }
      if (orgRes.data?.security_config) {
        setSecConfig(orgRes.data.security_config as Record<string, any>);
      }
    } catch (err) {
      console.warn('Using local justifications error:', err);
      setItems([]);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchJustifications();

    const supabase = createClient();
    const channel = supabase
      .channel('realtime_justifications_page')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'pointage_justifications' }, () => fetchJustifications())
      .on('postgres_changes', { event: '*', schema: 'public', table: 'pointage_organizations' }, () => fetchJustifications())
      .subscribe();

    return () => {
      supabase.removeChannel(channel);
    };
  }, [fetchJustifications]);

  const handleArbitrate = async (id: string, isApproved: boolean) => {
    setItems((prev) =>
      prev.map((item) => (item.id === id ? { ...item, status: isApproved ? 'APPROVED' : 'REJECTED' } : item))
    );

    try {
      const supabase = createClient();
      await supabase
        .from('pointage_justifications')
        .update({
          status: isApproved ? 'APPROVED' : 'REJECTED',
          reviewed_at: new Date().toISOString(),
          reviewed_by: 'Direction Gérance',
        })
        .eq('id', id);
    } catch (err) {
      console.error('Error updating justification status in Supabase:', err);
    }
  };

  const persistApprovedLeaves = async (nextLeaves: any[]) => {
    const activeOrgId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
    if (!activeOrgId) return;
    setSavingLeave(true);
    try {
      const nextCfg = { ...secConfig, approved_leaves: nextLeaves };
      const supabase = createClient();
      const { error } = await supabase
        .from('pointage_organizations')
        .update({ security_config: nextCfg })
        .eq('id', activeOrgId);
      if (error) throw error;
      setSecConfig(nextCfg);
    } finally {
      setSavingLeave(false);
    }
  };

  const handleAddLeave = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!leaveEmpId) return;
    const emp = employees.find((x) => x.id === leaveEmpId);
    const entry = {
      id: `lv-${Date.now()}`,
      employee_id: leaveEmpId,
      employee_name: emp?.full_name || 'Collaborateur',
      category: leaveCat,
      start_date: leaveStart,
      end_date: leaveEnd < leaveStart ? leaveStart : leaveEnd,
      reason: leaveReason.trim(),
      status: 'APPROVED',
      approved_by: 'Direction Web',
      created_at: new Date().toISOString(),
    };
    await persistApprovedLeaves([entry, ...approvedLeaves]);
    setLeaveReason('');
    setShowLeaveForm(false);
  };

  const pendingCount = items.filter((x) => x.status === 'PENDING').length;

  return (
    <div className="space-y-6">
      <Header
        title="Justifications, Retards & Congés"
        subtitle="Les retards justifiés restent tracés par intégrité RH ; les congés validés sont exclus des absences du classement"
        actionButton={
          <button
            onClick={fetchJustifications}
            disabled={loading}
            className="p-2 text-slate-500 hover:text-slate-700 bg-white border border-slate-200 rounded-xl transition shadow-sm cursor-pointer"
            title="Rafraîchir depuis Supabase"
          >
            <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
          </button>
        }
      />

      {/* Note d'architecture 100% textuel */}
      <div className="bg-slate-900 text-white p-5 rounded-2xl border border-slate-800 shadow-sm flex items-center justify-between">
        <div>
          <h3 className="font-extrabold text-sm mb-1 flex items-center gap-2">
            <MessageSquare className="w-4 h-4 text-emerald-400" />
            Intégrité RH &amp; Workflow 100% Textuel
          </h3>
          <p className="text-xs text-slate-300 max-w-2xl leading-relaxed">
            Accepter un justificatif marque le retard comme excusé sans effacer les minutes réelles. Pour les congés officiels ou permissions autorisées, planifiez-les ci-dessous pour éviter de pénaliser l&apos;employé au classement.
          </p>
        </div>
        <div className="text-right shrink-0">
          <span className="text-2xl font-extrabold text-amber-400">{pendingCount}</span>
          <p className="text-[10px] text-slate-400 font-bold uppercase">En attente</p>
        </div>
      </div>

      {/* Table des justifications */}
      <div className="bg-white rounded-2xl border border-slate-200/80 shadow-sm overflow-hidden">
        <div className="px-6 py-4 border-b border-slate-100 flex items-center justify-between">
          <h3 className="font-bold text-slate-800 text-sm flex items-center gap-2">
            <ClipboardCheck className="w-4 h-4 text-blue-600" />
            Demandes de Justification Soumises
          </h3>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="bg-slate-50/75 border-b border-slate-200/80 text-slate-400 font-bold uppercase tracking-wider">
                <th className="py-3 px-6">Collaborateur</th>
                <th className="py-3 px-4">Événement &amp; Date</th>
                <th className="py-3 px-4">Catégorie</th>
                <th className="py-3 px-4">Motif Explicatif (Texte)</th>
                <th className="py-3 px-4">Statut Décision</th>
                <th className="py-3 px-6 text-right">Arbitrage Gérant</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 text-slate-700">
              {items.length === 0 ? (
                <tr>
                  <td colSpan={6} className="py-12 text-center text-slate-400">
                    Aucune demande de justification pour cette organisation. Les retards ou absences déclarés par les collaborateurs apparaîtront ici.
                  </td>
                </tr>
              ) : (
                items.map((item) => (
                  <tr key={item.id} className="hover:bg-slate-50/80 transition">
                    <td className="py-3.5 px-6 font-semibold text-slate-900">
                      <div>{item.name}</div>
                      <div className="text-[11px] text-slate-400 font-normal">{item.role}</div>
                    </td>
                    <td className="py-3.5 px-4 font-medium text-slate-800">
                      <div>{item.type}</div>
                      <div className="text-[11px] text-slate-400">{item.date}</div>
                    </td>
                    <td className="py-3.5 px-4">
                      <span className="bg-slate-100 px-2 py-1 rounded-md text-[11px] font-medium text-slate-700">
                        {item.category}
                      </span>
                    </td>
                    <td className="py-3.5 px-4 text-slate-600 italic max-w-xs">
                      &quot;{item.reason}&quot;
                    </td>
                    <td className="py-3.5 px-4">
                      {item.status === 'PENDING' && (
                        <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-amber-500/10 text-amber-600 font-extrabold text-[11px]">
                          <Clock className="w-3 h-3 text-amber-600" />
                          <span>En attente</span>
                        </span>
                      )}
                      {item.status === 'APPROVED' && (
                        <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-emerald-500/10 text-emerald-600 font-extrabold text-[11px]">
                          <Check className="w-3 h-3 text-emerald-600" />
                          <span>Excusé</span>
                        </span>
                      )}
                      {item.status === 'REJECTED' && (
                        <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-red-500/10 text-red-600 font-extrabold text-[11px]">
                          <X className="w-3 h-3 text-red-600" />
                          <span>Refusé</span>
                        </span>
                      )}
                    </td>
                    <td className="py-3.5 px-6 text-right">
                      {item.status === 'PENDING' ? (
                        <div className="flex items-center justify-end gap-1.5">
                          <button
                            onClick={() => handleArbitrate(item.id, true)}
                            className="px-2.5 py-1 rounded-lg bg-emerald-600 text-white font-bold hover:bg-emerald-700 transition flex items-center gap-1 text-[11px] cursor-pointer"
                          >
                            <Check className="w-3 h-3" />
                            <span>Approuver</span>
                          </button>
                          <button
                            onClick={() => handleArbitrate(item.id, false)}
                            className="px-2.5 py-1 rounded-lg bg-red-600 text-white font-bold hover:bg-red-700 transition flex items-center gap-1 text-[11px] cursor-pointer"
                          >
                            <X className="w-3 h-3" />
                            <span>Refuser</span>
                          </button>
                        </div>
                      ) : (
                        <span className="text-[11px] text-slate-400 font-medium">Arbitré</span>
                      )}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Section Congés & Permissions validés */}
      <div className="bg-white rounded-2xl border border-slate-200/80 shadow-sm overflow-hidden">
        <div className="px-6 py-4 border-b border-slate-100 flex flex-wrap items-center justify-between gap-2">
          <div>
            <h3 className="font-bold text-slate-800 text-sm flex items-center gap-2">
              <Calendar className="w-4 h-4 text-sky-600" />
              Congés Officiels &amp; Permissions Validées ({approvedLeaves.length})
            </h3>
            <p className="text-[11px] text-slate-500">
              Soustraits automatiquement des jours attendus dans le classement de ponctualité
            </p>
          </div>
          <button
            type="button"
            onClick={() => setShowLeaveForm((v) => !v)}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-sky-600 hover:bg-sky-700 text-white text-xs font-bold transition cursor-pointer"
          >
            <Plus className="w-3.5 h-3.5" />
            <span>Planifier un congé</span>
          </button>
        </div>

        {showLeaveForm && (
          <form onSubmit={handleAddLeave} className="p-5 bg-sky-50/60 border-b border-sky-100 grid grid-cols-1 md:grid-cols-5 gap-3 text-xs">
            <select
              value={leaveEmpId}
              onChange={(e) => setLeaveEmpId(e.target.value)}
              className="px-3 py-2 rounded-xl border border-slate-200 bg-white font-bold"
              required
            >
              {employees.map((e) => (
                <option key={e.id} value={e.id}>{e.full_name}</option>
              ))}
            </select>
            <select
              value={leaveCat}
              onChange={(e) => setLeaveCat(e.target.value)}
              className="px-3 py-2 rounded-xl border border-slate-200 bg-white font-bold"
            >
              <option value="CONGE_ANNUEL">🏖️ Congé officiel</option>
              <option value="PERMISSION">📝 Permission</option>
              <option value="MALADIE">🏥 Arrêt maladie</option>
              <option value="MISSION_EXTERIEURE">🚗 Course / Mission</option>
            </select>
            <input type="date" value={leaveStart} onChange={(e) => setLeaveStart(e.target.value)} className="px-3 py-2 rounded-xl border border-slate-200 bg-white font-bold" required />
            <input type="date" value={leaveEnd} onChange={(e) => setLeaveEnd(e.target.value)} className="px-3 py-2 rounded-xl border border-slate-200 bg-white font-bold" required />
            <div className="flex gap-2">
              <input
                type="text"
                placeholder="Motif RH"
                value={leaveReason}
                onChange={(e) => setLeaveReason(e.target.value)}
                className="flex-1 px-3 py-2 rounded-xl border border-slate-200 bg-white"
              />
              <button
                type="submit"
                disabled={savingLeave}
                className="px-3 py-2 rounded-xl bg-emerald-600 text-white font-bold hover:bg-emerald-700 cursor-pointer"
              >
                OK
              </button>
            </div>
          </form>
        )}

        <div className="p-4 space-y-2 text-xs">
          {approvedLeaves.length === 0 ? (
            <div className="py-6 text-center text-slate-400">
              Aucun congé planifié pour le moment.
            </div>
          ) : (
            approvedLeaves.map((lv: any) => (
              <div key={lv.id} className="p-3 rounded-xl bg-slate-50 border border-slate-200/80 flex items-center justify-between gap-3">
                <div>
                  <div className="font-bold text-slate-900">{lv.employee_name || 'Collaborateur'}</div>
                  <div className="text-[11px] text-sky-700 font-semibold">
                    {lv.category} • Du {lv.start_date} au {lv.end_date}
                    {lv.reason ? ` • ${lv.reason}` : ''}
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => persistApprovedLeaves(approvedLeaves.filter((x: any) => x.id !== lv.id))}
                  className="p-1.5 text-rose-600 hover:bg-rose-50 rounded-lg transition cursor-pointer"
                  title="Retirer cette autorisation"
                >
                  <Trash2 className="w-4 h-4" />
                </button>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
}
