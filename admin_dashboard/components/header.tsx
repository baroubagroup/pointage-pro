'use client';

import { useState, useEffect, useRef } from 'react';
import { useRouter } from 'next/navigation';
import {
  Search,
  Bell,
  X,
  User,
  ArrowRight,
  ChevronRight,
  Command,
  Inbox,
} from 'lucide-react';
import { createClient } from '@/lib/supabase/client';

interface HeaderProps {
  title: string;
  subtitle?: string;
  actionButton?: React.ReactNode;
}

interface SearchResult {
  id: string;
  title: string;
  subtitle: string;
  type: 'employee' | 'page' | 'site';
  href: string;
}

export function Header({ title, subtitle, actionButton }: HeaderProps) {
  const router = useRouter();

  const [isSearchOpen, setIsSearchOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [searchResults, setSearchResults] = useState<SearchResult[]>([]);
  const [isSearching, setIsSearching] = useState(false);
  const searchInputRef = useRef<HTMLInputElement>(null);

  const [isDrawerOpen, setIsDrawerOpen] = useState(false);
  const [unreadCount, setUnreadCount] = useState(0);
  const [recentEvents, setRecentEvents] = useState<any[]>([]);
  const [currentTime, setCurrentTime] = useState<string>('');

  const fetchRecentEvents = async () => {
    try {
      const supabase = createClient();
      const activeOrgId =
        typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
      if (!activeOrgId) {
        setRecentEvents([]);
        setUnreadCount(0);
        return;
      }

      const [justifsRes, logsRes] = await Promise.all([
        supabase
          .from('pointage_justifications')
          .select('*, pointage_employees(full_name)')
          .eq('org_id', activeOrgId)
          .order('created_at', { ascending: false })
          .limit(3),
        supabase
          .from('pointage_logs')
          .select('*, pointage_employees(full_name, role)')
          .eq('org_id', activeOrgId)
          .order('recorded_at_utc', { ascending: false })
          .limit(4),
      ]);

      const justifs = justifsRes.data;
      const logs = logsRes.data;
      const events: any[] = [];
      let unread = 0;

      const formatNotificationTime = (date: Date): string => {
        const diffSec = Math.floor((Date.now() - date.getTime()) / 1000);
        if (diffSec < 60) return "À l'instant";
        const diffMin = Math.floor(diffSec / 60);
        if (diffMin < 60) return `Il y a ${diffMin} min`;
        const diffHours = Math.floor(diffMin / 60);
        if (diffHours < 24) return `Il y a ${diffHours}h`;
        const diffDays = Math.floor(diffHours / 24);
        return `Il y a ${diffDays}j`;
      };

      if (justifs && justifs.length > 0) {
        justifs.forEach((j: any) => {
          const timeAgo = formatNotificationTime(new Date(j.created_at));
          const isPending = j.status === 'PENDING';
          if (isPending) unread++;
          events.push({
            id: `j-${j.id}`,
            title: isPending
              ? 'Justification en attente'
              : `Justification ${j.status === 'APPROVED' ? 'Approuvée' : 'Rejetée'}`,
            desc: `${j.pointage_employees?.full_name || 'Collaborateur'} : ${j.reason_text || 'Déclaration mobile'}`,
            time: timeAgo,
            type: isPending ? 'warning' : 'info',
            href: '/justifications',
          });
        });
      }

      if (logs && logs.length > 0) {
        logs.forEach((l: any) => {
          const timeAgo = formatNotificationTime(new Date(l.recorded_at_utc || l.created_at));
          const rawType = (l.punch_type || 'CHECK_IN').toUpperCase();
          const labelType =
            rawType.includes('OUT') ? 'Départ' : rawType.includes('BREAK') ? 'Pause' : 'Arrivée';
          events.push({
            id: `l-${l.id}`,
            title: `Pointage ${labelType}`,
            desc: `${l.pointage_employees?.full_name || 'Collaborateur'} (${Math.round(
              l.distance_to_site_meters || 0
            )}m du site)`,
            time: timeAgo,
            type: 'success',
            href: '/pointages',
          });
        });
      }

      setRecentEvents(events);
      setUnreadCount(unread);
    } catch (err) {
      console.warn('Recent events fetch error:', err);
    }
  };

  useEffect(() => {
    fetchRecentEvents();
    const onOrgUpdated = () => fetchRecentEvents();
    window.addEventListener('pointage_org_updated', onOrgUpdated);
    return () => window.removeEventListener('pointage_org_updated', onOrgUpdated);
  }, []);

  useEffect(() => {
    const updateTime = () => {
      const now = new Date();
      setCurrentTime(
        now.toLocaleTimeString('fr-FR', {
          hour: '2-digit',
          minute: '2-digit',
          second: '2-digit',
        })
      );
    };
    updateTime();
    const interval = setInterval(updateTime, 1000);
    return () => clearInterval(interval);
  }, []);

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key === 'k') {
        e.preventDefault();
        setIsSearchOpen((prev) => !prev);
      } else if (e.key === 'Escape') {
        setIsSearchOpen(false);
        setIsDrawerOpen(false);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  useEffect(() => {
    if (isSearchOpen) {
      setTimeout(() => searchInputRef.current?.focus(), 50);
    } else {
      setSearchQuery('');
      setSearchResults([]);
    }
  }, [isSearchOpen]);

  useEffect(() => {
    const currentOrgCode =
      (typeof window !== 'undefined' ? localStorage.getItem('pointage_org_code') : null) ||
      'Entreprise';

    if (!searchQuery.trim()) {
      setSearchResults([
        {
          id: 'p-1',
          title: 'Cockpit Direction',
          subtitle: 'Synthèse des présences et indicateurs du jour',
          type: 'page',
          href: '/dashboard',
        },
        {
          id: 'p-2',
          title: 'Journal des Pointages',
          subtitle: 'Historique complet et export Excel',
          type: 'page',
          href: '/pointages',
        },
        {
          id: 'p-3',
          title: 'Personnel & Effectif',
          subtitle: 'Gestion des collaborateurs et quotas',
          type: 'page',
          href: '/employes',
        },
        {
          id: 'p-4',
          title: 'Relevés & Paie RH',
          subtitle: 'Feuilles d’heures mensuelles et retards',
          type: 'page',
          href: '/releves',
        },
        {
          id: 'p-5',
          title: 'Sites & Périmètres Géofencing',
          subtitle: 'Zones GPS et Wi-Fi de bâtiment',
          type: 'page',
          href: '/parametres?tab=sites',
        },
        {
          id: 'p-6',
          title: 'Paramètres & Hub',
          subtitle: `Configuration générale (${currentOrgCode})`,
          type: 'page',
          href: '/parametres',
        },
      ]);
      return;
    }

    const query = searchQuery.toLowerCase();
    setIsSearching(true);

    const timer = setTimeout(async () => {
      try {
        const supabase = createClient();
        const activeOrgId =
          typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
        let results: SearchResult[] = [];

        if (activeOrgId) {
          const { data: emps } = await supabase
            .from('pointage_employees')
            .select('id, full_name, employee_matricule, role, department')
            .eq('org_id', activeOrgId)
            .or(
              `full_name.ilike.%${query}%,employee_matricule.ilike.%${query}%,department.ilike.%${query}%`
            )
            .limit(8);

          if (emps && emps.length > 0) {
            results = emps.map((emp: any) => ({
              id: emp.id,
              title: emp.full_name,
              subtitle: `Matricule : ${emp.employee_matricule || 'N/A'} • ${
                emp.department || emp.role || 'Collaborateur'
              }`,
              type: 'employee',
              href: '/employes',
            }));
          }
        }

        const pages = [
          { title: 'Cockpit Direction', subtitle: 'Tableau de bord', href: '/dashboard' },
          { title: 'Employés & Enrôlement', subtitle: 'Effectif', href: '/employes' },
          { title: 'Classement & VIP', subtitle: 'Scores & Barème', href: '/classement' },
          { title: 'Justifications & Congés', subtitle: 'Arbitrage RH', href: '/justifications' },
          { title: 'Relevés & Paie RH', subtitle: 'Rapports et export', href: '/releves' },
          { title: 'Sites & Géofencing', subtitle: 'Périmètre GPS / Wi-Fi', href: '/parametres?tab=sites' },
        ];

        pages.forEach((p, idx) => {
          if (p.title.toLowerCase().includes(query) || p.subtitle.toLowerCase().includes(query)) {
            results.push({
              id: `page-${idx}`,
              title: p.title,
              subtitle: p.subtitle,
              type: 'page',
              href: p.href,
            });
          }
        });

        setSearchResults(results);
      } catch (err) {
        console.warn('Search query error:', err);
      } finally {
        setIsSearching(false);
      }
    }, 200);

    return () => clearTimeout(timer);
  }, [searchQuery]);

  const handleSelectResult = (href: string) => {
    setIsSearchOpen(false);
    router.push(href);
  };

  return (
    <>
      {/* En-tête flush edge-to-edge aligné sur la barre latérale */}
      <header className="-mx-4 -mt-4 sm:-mx-7 sm:-mt-7 mb-6 bg-white/95 backdrop-blur-xl border-b border-slate-200/80 px-4 sm:px-7 py-3.5 sm:py-4 flex flex-col lg:flex-row lg:items-center justify-between gap-3 shadow-2xs md:sticky md:top-0 z-30">
        <div className="min-w-0">
          <h2 className="text-lg sm:text-xl font-black text-slate-900 tracking-tight leading-tight truncate">
            {title}
          </h2>
          {subtitle && (
            <p className="text-xs text-slate-500 font-medium mt-0.5 leading-snug line-clamp-1">
              {subtitle}
            </p>
          )}
        </div>

        <div className="flex items-center flex-wrap gap-2 shrink-0">
          {actionButton}

          <button
            type="button"
            onClick={() => setIsSearchOpen(true)}
            className="flex items-center gap-2 bg-[#F4F7FD] hover:bg-blue-50/80 text-slate-600 hover:text-slate-900 text-xs px-3 py-2 rounded-xl border border-slate-200/90 transition cursor-pointer group"
            title="Rechercher un collaborateur ou une page (Ctrl + K)"
          >
            <Search className="w-3.5 h-3.5 text-slate-400 group-hover:text-[#1D4ED8] transition" />
            <span className="font-semibold hidden sm:inline">Rechercher</span>
            <kbd className="hidden xl:inline-flex items-center gap-0.5 bg-white border border-slate-200 text-slate-400 text-[10px] font-mono px-1.5 py-0.5 rounded">
              Ctrl K
            </kbd>
          </button>

          <button
            type="button"
            onClick={() => {
              setIsDrawerOpen((prev) => !prev);
              setUnreadCount(0);
            }}
            className="relative p-2 text-slate-600 hover:text-slate-900 bg-white hover:bg-slate-50 border border-slate-200/90 rounded-xl transition cursor-pointer"
            title="Activité & notifications en direct"
          >
            <Bell className="w-4 h-4" />
            {unreadCount > 0 && (
              <span className="absolute -top-1 -right-1 w-4 h-4 bg-rose-600 text-white text-[10px] font-black rounded-full flex items-center justify-center">
                {unreadCount}
              </span>
            )}
          </button>

          <div className="hidden sm:flex items-center space-x-2 bg-[#F4F7FD] px-3 py-2 rounded-xl border border-slate-200/80">
            <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
            <span className="text-xs font-mono font-bold text-slate-800">
              {currentTime || '--:--:--'}
            </span>
          </div>
        </div>
      </header>

      {/* ==================== RECHERCHE GLOBALE ==================== */}
      {isSearchOpen && (
        <div className="fixed inset-0 z-50 flex items-start justify-center pt-20 p-4 bg-slate-950/60 backdrop-blur-sm">
          <div className="bg-white rounded-3xl border border-slate-200 shadow-2xl w-full max-w-xl overflow-hidden flex flex-col">
            <div className="p-4 border-b border-slate-100 flex items-center gap-3 bg-slate-50/70">
              <Search className="w-5 h-5 text-[#1D4ED8] shrink-0" />
              <input
                ref={searchInputRef}
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Rechercher un collaborateur, matricule ou module..."
                className="w-full bg-transparent text-sm text-slate-900 placeholder-slate-400 focus:outline-none font-medium"
              />
              <button
                type="button"
                onClick={() => setIsSearchOpen(false)}
                className="p-1 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-200/50 transition cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="max-h-80 overflow-y-auto p-3 space-y-1">
              {isSearching ? (
                <div className="py-8 text-center text-xs text-slate-400 flex items-center justify-center gap-2">
                  <div className="w-3.5 h-3.5 border-2 border-[#1D4ED8] border-t-transparent rounded-full animate-spin" />
                  <span>Recherche en cours...</span>
                </div>
              ) : searchResults.length === 0 ? (
                <div className="py-8 text-center text-xs text-slate-400">
                  Aucun résultat pour « {searchQuery} »
                </div>
              ) : (
                searchResults.map((item) => (
                  <div
                    key={item.id}
                    onClick={() => handleSelectResult(item.href)}
                    className="flex items-center justify-between p-3 rounded-xl hover:bg-blue-50/70 cursor-pointer transition group"
                  >
                    <div className="flex items-center gap-3 min-w-0">
                      <div
                        className={`w-8 h-8 rounded-lg flex items-center justify-center shrink-0 ${
                          item.type === 'employee'
                            ? 'bg-blue-100 text-[#1D4ED8]'
                            : 'bg-slate-100 text-slate-600'
                        }`}
                      >
                        {item.type === 'employee' ? (
                          <User className="w-4 h-4" />
                        ) : (
                          <Command className="w-4 h-4" />
                        )}
                      </div>
                      <div className="truncate">
                        <div className="text-xs font-bold text-slate-900 group-hover:text-[#1D4ED8] transition">
                          {item.title}
                        </div>
                        <div className="text-[11px] text-slate-400 truncate">{item.subtitle}</div>
                      </div>
                    </div>
                    <ChevronRight className="w-4 h-4 text-slate-300 group-hover:text-[#1D4ED8] transition shrink-0" />
                  </div>
                ))
              )}
            </div>

            <div className="px-4 py-2.5 bg-slate-50 border-t border-slate-100 flex items-center justify-between text-[11px] text-slate-400">
              <span>Échap pour fermer</span>
              <span>Navigation rapide Watillo</span>
            </div>
          </div>
        </div>
      )}

      {/* ==================== VOLET D'ACTIVITÉ EN DIRECT ==================== */}
      {isDrawerOpen && (
        <div className="fixed inset-0 z-50 flex justify-end bg-slate-950/40 backdrop-blur-2xs">
          <div className="w-full max-w-md bg-white h-full shadow-2xl flex flex-col border-l border-slate-200">
            <div className="p-5 border-b border-slate-100 flex items-center justify-between bg-[#F4F7FD]">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-xl bg-blue-100 text-[#1D4ED8] flex items-center justify-center">
                  <Bell className="w-4 h-4" />
                </div>
                <div>
                  <h3 className="font-black text-sm text-slate-900">Activité en Direct</h3>
                  <p className="text-[11px] text-slate-500">Pointages &amp; justifications récentes</p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setIsDrawerOpen(false)}
                className="p-1.5 text-slate-400 hover:text-slate-700 rounded-full hover:bg-slate-200/60 transition cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="flex-1 overflow-y-auto p-4 space-y-3">
              {recentEvents.length === 0 ? (
                <div className="py-16 px-6 text-center space-y-3">
                  <div className="w-12 h-12 rounded-2xl bg-slate-100 text-slate-400 flex items-center justify-center mx-auto">
                    <Inbox className="w-6 h-6" />
                  </div>
                  <p className="text-sm font-bold text-slate-800">Aucune notification pour le moment</p>
                  <p className="text-xs text-slate-500 leading-relaxed">
                    Les arrivées de votre équipe et les demandes de justification apparaîtront ici en temps réel.
                  </p>
                </div>
              ) : (
                recentEvents.map((evt) => (
                  <div
                    key={evt.id}
                    onClick={() => {
                      setIsDrawerOpen(false);
                      router.push(evt.href);
                    }}
                    className="p-3.5 rounded-2xl border border-slate-200/80 hover:border-blue-300 hover:shadow-xs transition cursor-pointer bg-white"
                  >
                    <div className="flex items-start justify-between gap-2 mb-1">
                      <span
                        className={`text-[10px] font-extrabold uppercase px-2 py-0.5 rounded-full ${
                          evt.type === 'warning'
                            ? 'bg-amber-100 text-amber-800'
                            : evt.type === 'success'
                              ? 'bg-emerald-100 text-emerald-800'
                              : 'bg-blue-100 text-blue-800'
                        }`}
                      >
                        {evt.title}
                      </span>
                      <span className="text-[10px] text-slate-400 font-medium">{evt.time}</span>
                    </div>
                    <p className="text-xs text-slate-700 font-semibold leading-relaxed mt-1">
                      {evt.desc}
                    </p>
                    <div className="mt-2 flex items-center gap-1 text-[11px] text-[#1D4ED8] font-bold">
                      <span>Consulter</span>
                      <ArrowRight className="w-3 h-3" />
                    </div>
                  </div>
                ))
              )}
            </div>

            <div className="p-4 border-t border-slate-100 bg-slate-50 flex items-center justify-between">
              <span className="text-xs text-slate-500 font-medium">Temps réel activé</span>
              <button
                type="button"
                onClick={() => {
                  setIsDrawerOpen(false);
                  router.push('/justifications');
                }}
                className="text-xs font-bold text-[#1D4ED8] hover:underline cursor-pointer"
              >
                Voir les justifications &rarr;
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  );
}
