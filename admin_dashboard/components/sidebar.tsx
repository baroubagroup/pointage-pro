'use client';

import { useState, useEffect, Suspense } from 'react';
import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import {
  PieChart,
  Users,
  ClipboardCheck,
  CalendarDays,
  MapPin,
  FileSpreadsheet,
  LogOut,
  Building2,
  Copy,
  Check,
  ClipboardList,
  ChevronRight,
  ChevronLeft,
  Shield,
  Info,
  Smartphone,
  Menu,
  X,
  RefreshCw,
  Trophy,
  Settings,
  Award,
  Download,
} from 'lucide-react';
import { createClient } from '@/lib/supabase/client';
import { resolveOrgPlan } from '@/lib/plans';
import { WatilloLogo } from '@/components/watillo-logo';

const OP_ITEMS = [
  { href: '/dashboard', label: 'Cockpit Direction', icon: PieChart },
  { href: '/pointages', label: 'Journal des Pointages', icon: ClipboardList },
  { href: '/employes', label: 'Personnel & Effectif', icon: Users },
  { href: '/classement', label: 'Classement & VIP', icon: Trophy },
  { href: '/justifications', label: 'Justifications & Congés', icon: ClipboardCheck },
  { href: '/releves', label: 'Relevés & Paie RH', icon: FileSpreadsheet },
];

const SETTINGS_SUB_ITEMS = [
  { tab: 'general', label: 'Organisation & Métier', icon: Building2 },
  { tab: 'abonnement', label: 'Abonnement & Quotas', icon: Award },
  { tab: 'sites', label: 'Sites & Géofencing', icon: MapPin },
  { tab: 'plannings', label: 'Plannings & Horaires', icon: CalendarDays },
  { tab: 'securite', label: 'Sécurité Anti-Triche', icon: Shield },
];

function SettingsNavSection({
  isSettingsActive,
  isCollapsed,
}: {
  isSettingsActive: boolean;
  isCollapsed: boolean;
}) {
  const pathname = usePathname();
  const searchParams = useSearchParams();
  const router = useRouter();

  const [isOpen, setIsOpen] = useState(isSettingsActive);
  const currentTab = searchParams.get('tab') || 'general';

  useEffect(() => {
    if (isSettingsActive) setIsOpen(true);
  }, [isSettingsActive]);

  const handleToggle = (e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();
    setIsOpen((prev) => !prev);
  };

  if (isCollapsed) {
    return (
      <div className="mt-4 pt-4 border-t border-white/10">
        <Link
          href="/parametres?tab=general"
          title="Paramètres & Gouvernance"
          className={`w-full flex items-center justify-center p-3 rounded-2xl transition group relative cursor-pointer ${
            isSettingsActive
              ? 'bg-[#1D4ED8] text-white shadow-sm shadow-blue-600/30'
              : 'text-slate-400 hover:text-white hover:bg-white/5'
          }`}
        >
          <Settings className="w-5 h-5 shrink-0" />
          <span className="absolute left-full ml-3 px-2.5 py-1 bg-[#0B1224] text-white text-xs font-bold rounded-lg shadow-xl opacity-0 group-hover:opacity-100 pointer-events-none transition whitespace-nowrap z-50 border border-white/15">
            Paramètres &amp; Hub
          </span>
        </Link>
      </div>
    );
  }

  return (
    <div className="mt-5 pt-4 border-t border-white/10">
      <div className="flex items-center justify-between px-3 mb-1.5">
        <span className="text-[10px] uppercase font-extrabold tracking-wider text-slate-400/80">
          Gouvernance Entreprise
        </span>
        <button
          type="button"
          onClick={handleToggle}
          title={isOpen ? 'Replier' : 'Dérouler'}
          className="text-[10px] font-bold text-slate-400 hover:text-white transition cursor-pointer"
        >
          {isOpen ? 'Replier' : 'Dérouler'}
        </button>
      </div>

      <div
        onClick={() => router.push('/parametres?tab=general')}
        className={`w-full flex items-center justify-between px-3 py-2.5 rounded-2xl transition text-xs font-bold cursor-pointer select-none ${
          isSettingsActive
            ? 'bg-white/10 text-white border border-white/15 shadow-xs'
            : 'text-slate-300 hover:text-white hover:bg-white/5'
        }`}
      >
        <div className="flex items-center space-x-3">
          <Settings className="w-4 h-4 shrink-0 text-sky-400" />
          <span>Paramètres &amp; Hub</span>
        </div>

        <button
          type="button"
          onClick={handleToggle}
          aria-label={isOpen ? 'Replier les paramètres' : 'Dérouler les paramètres'}
          className="p-1 hover:bg-white/10 rounded-lg text-slate-400 hover:text-white transition cursor-pointer"
        >
          <ChevronRight
            className={`w-3.5 h-3.5 transition-transform duration-200 ${
              isOpen ? 'rotate-90 text-sky-400' : 'text-slate-500'
            }`}
          />
        </button>
      </div>

      {isOpen && (
        <div className="mt-1.5 ml-3 pl-2.5 border-l border-white/10 space-y-1 text-xs">
          {SETTINGS_SUB_ITEMS.map((sub) => {
            const SubIcon = sub.icon;
            const isTabActive =
              (pathname.startsWith('/parametres') && currentTab === sub.tab) ||
              (pathname === '/sites' && sub.tab === 'sites') ||
              (pathname === '/plannings' && sub.tab === 'plannings') ||
              (pathname === '/securite' && sub.tab === 'securite');

            return (
              <Link
                key={sub.tab}
                href={`/parametres?tab=${sub.tab}`}
                className={`w-full flex items-center justify-between px-2.5 py-2 rounded-xl transition cursor-pointer ${
                  isTabActive
                    ? 'bg-[#1D4ED8]/30 text-white font-bold border border-blue-400/30'
                    : 'text-slate-400 hover:text-white hover:bg-white/5'
                }`}
              >
                <div className="flex items-center space-x-2.5 truncate">
                  <SubIcon className={`w-3.5 h-3.5 shrink-0 ${isTabActive ? 'text-sky-300' : 'text-slate-500'}`} />
                  <span className="truncate">{sub.label}</span>
                </div>
                {isTabActive && <span className="w-1.5 h-1.5 rounded-full bg-sky-400 shrink-0" />}
              </Link>
            );
          })}
        </div>
      )}
    </div>
  );
}

export function Sidebar() {
  const pathname = usePathname();
  const router = useRouter();
  const [orgName, setOrgName] = useState('Mon Entreprise');
  const [orgCode, setOrgCode] = useState('ORG-WATILLO');
  const [currentOrgId, setCurrentOrgId] = useState<string | null>(null);
  const [orgLogo, setOrgLogo] = useState<string | null>(null);
  const [planBadge, setPlanBadge] = useState<string>('');
  const [copiedCode, setCopiedCode] = useState(false);
  const [isCollapsed, setIsCollapsed] = useState(false);
  const [pendingJustifCount, setPendingJustifCount] = useState<number>(0);
  const [isMobileMenuOpen, setIsMobileMenuOpen] = useState(false);

  useEffect(() => {
    setIsMobileMenuOpen(false);
  }, [pathname]);

  useEffect(() => {
    const fetchPendingJustifs = async () => {
      try {
        const supabase = createClient();
        const activeId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
        if (!activeId) return;

        const { count } = await supabase
          .from('pointage_justifications')
          .select('id', { count: 'exact', head: true })
          .eq('org_id', activeId)
          .eq('status', 'PENDING');

        setPendingJustifCount(count || 0);
      } catch {}
    };
    fetchPendingJustifs();

    const supabase = createClient();
    const channel = supabase
      .channel('realtime_sidebar_justifs')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'pointage_justifications' }, () => {
        fetchPendingJustifs();
      })
      .subscribe();

    return () => {
      supabase.removeChannel(channel);
    };
  }, [currentOrgId]);

  useEffect(() => {
    if (typeof window !== 'undefined') {
      const savedCollapsed = localStorage.getItem('pointage_sidebar_collapsed');
      if (savedCollapsed !== null) {
        setIsCollapsed(savedCollapsed === 'true');
      }
      const localLogo = localStorage.getItem('pointage_org_logo');
      if (localLogo) setOrgLogo(localLogo);
      const localCode = localStorage.getItem('pointage_org_code');
      if (localCode) setOrgCode(localCode);
      const localName = localStorage.getItem('pointage_org_name');
      const localId = localStorage.getItem('pointage_org_id');
      if (localName === 'BAROUBA PRO' || localId === '00000000-0000-0000-0000-000000000001') {
        localStorage.removeItem('pointage_org_name');
        localStorage.removeItem('pointage_org_id');
        localStorage.removeItem('pointage_org_code');
      } else {
        if (localName) setOrgName(localName);
        if (localId) setCurrentOrgId(localId);
      }
    }
  }, []);

  const toggleCollapse = () => {
    setIsCollapsed((prev) => {
      const next = !prev;
      if (typeof window !== 'undefined') {
        localStorage.setItem('pointage_sidebar_collapsed', String(next));
      }
      return next;
    });
  };

  useEffect(() => {
    const getCookieVal = (name: string): string | null => {
      if (typeof document === 'undefined') return null;
      const m = document.cookie.match(new RegExp('(^| )' + name + '=([^;]+)'));
      return m ? decodeURIComponent(m[2]) : null;
    };

    const applyOrgToSidebar = (current: any) => {
      setOrgName(current.name);
      setOrgCode(current.org_code);
      setCurrentOrgId(current.id);
      setOrgLogo(current.security_config?.org_logo || null);
      const { plan, maxEmployees } = resolveOrgPlan(current.security_config);
      setPlanBadge(maxEmployees ? `${plan.name} • ${maxEmployees} max` : `${plan.name} • Illimité`);
      if (typeof window !== 'undefined') {
        localStorage.setItem('pointage_org_id', current.id);
        localStorage.setItem('pointage_org_name', current.name);
        localStorage.setItem('pointage_org_code', current.org_code);
        localStorage.setItem('pointage_subscription_plan', plan.id);
        localStorage.setItem('pointage_security_config', JSON.stringify(current.security_config || {}));
        document.cookie = `pointage_active_org_id=${current.id}; path=/; max-age=86400; SameSite=Lax`;
        document.cookie = `pointage_active_org_code=${encodeURIComponent(current.org_code)}; path=/; max-age=86400; SameSite=Lax`;
      }
    };

    const fetchOrg = async () => {
      try {
        const supabase = createClient();
        const activeId =
          (typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null) ||
          getCookieVal('pointage_active_org_id');
        const activeCode =
          (typeof window !== 'undefined' ? localStorage.getItem('pointage_org_code') : null) ||
          getCookieVal('pointage_active_org_code');

        if (!activeId && !activeCode) return;

        let orgQuery = supabase
          .from('pointage_organizations')
          .select('id, name, org_code, security_config, created_at');

        if (activeId) {
          orgQuery = orgQuery.eq('id', activeId);
        } else if (activeCode) {
          orgQuery = orgQuery.eq('org_code', activeCode);
        }

        const { data: current } = await orgQuery.maybeSingle();
        if (current) {
          applyOrgToSidebar(current);
        }
      } catch (e) {
        console.warn('Sidebar fetch org error:', e);
      }
    };
    fetchOrg();

    const handleOrgUpdate = () => {
      if (typeof window !== 'undefined') {
        const localLogo = localStorage.getItem('pointage_org_logo');
        if (localLogo !== null) setOrgLogo(localLogo || null);
        const localName = localStorage.getItem('pointage_org_name');
        if (localName) setOrgName(localName);
        const localCode = localStorage.getItem('pointage_org_code');
        if (localCode) setOrgCode(localCode);
        const localId = localStorage.getItem('pointage_org_id');
        if (localId) setCurrentOrgId(localId);
        try {
          const rawSc = localStorage.getItem('pointage_security_config');
          if (rawSc) {
            const { plan, maxEmployees } = resolveOrgPlan(JSON.parse(rawSc));
            setPlanBadge(maxEmployees ? `${plan.name} • ${maxEmployees} max` : `${plan.name} • Illimité`);
          }
        } catch {}
      }
    };
    window.addEventListener('pointage_org_updated', handleOrgUpdate);
    return () => window.removeEventListener('pointage_org_updated', handleOrgUpdate);
  }, []);

  const handleCopyCode = (e?: React.MouseEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    navigator.clipboard.writeText(orgCode);
    setCopiedCode(true);
    setTimeout(() => setCopiedCode(false), 2000);
  };

  const handleLogout = async () => {
    document.cookie = 'pointage_manager_session=; path=/; expires=Thu, 01 Jan 1970 00:00:00 GMT';
    document.cookie = 'pointage_active_org_id=; path=/; expires=Thu, 01 Jan 1970 00:00:00 GMT';
    document.cookie = 'pointage_active_org_code=; path=/; expires=Thu, 01 Jan 1970 00:00:00 GMT';
    if (typeof window !== 'undefined') {
      localStorage.removeItem('pointage_org_id');
      localStorage.removeItem('pointage_org_name');
      localStorage.removeItem('pointage_org_code');
      localStorage.removeItem('pointage_org_logo');
      localStorage.removeItem('pointage_manager_name');
      localStorage.removeItem('pointage_manager_email');
      localStorage.removeItem('pointage_manager_phone');
      localStorage.removeItem('pointage_security_config');
      localStorage.removeItem('pointage_subscription_plan');
    }
    try {
      const supabase = createClient();
      await supabase.auth.signOut();
    } catch {}
    router.push('/login?logout=true');
  };

  const handleOtaUpdate = async () => {
    setIsMobileMenuOpen(false);
    if (typeof window !== 'undefined') {
      router.refresh();
      window.location.reload();
    }
  };

  const isSettingsActive =
    pathname.startsWith('/parametres') ||
    pathname === '/sites' ||
    pathname === '/plannings' ||
    pathname === '/securite';

  const orgInitials =
    orgName
      .split(/\s+/)
      .map((w) => w[0])
      .join('')
      .slice(0, 2)
      .toUpperCase() || 'W';

  return (
    <>
      {/* 1. BARRE LATÉRALE BUREAU FIXE (Sticky Full Height) */}
      <aside
        className={`bg-[#0B1224] text-white flex-col justify-between hidden md:flex shrink-0 md:sticky md:top-0 md:h-screen overflow-y-auto border-r border-slate-800/80 select-none transition-all duration-300 ease-in-out ${
          isCollapsed ? 'w-20' : 'w-64'
        }`}
      >
        <div>
          {/* En-tête Marque + Entreprise active */}
          <div className={`p-4 border-b border-white/10 ${isCollapsed ? 'flex flex-col items-center gap-3' : 'space-y-3'}`}>
            <div className="flex items-center justify-between w-full">
              <div className={`flex items-center ${isCollapsed ? 'justify-center w-full' : 'space-x-2.5 overflow-hidden min-w-0'}`}>
                {orgLogo ? (
                  <img
                    src={orgLogo}
                    alt={orgName}
                    className="w-9 h-9 rounded-xl object-cover shrink-0 border border-white/20 bg-white shadow-sm"
                  />
                ) : (
                  <div className="w-9 h-9 rounded-xl bg-gradient-to-br from-[#1D4ED8] to-[#2563EB] flex items-center justify-center text-white font-black text-xs shadow-sm shrink-0 border border-blue-400/30">
                    {orgInitials}
                  </div>
                )}

                {!isCollapsed && (
                  <div className="overflow-hidden min-w-0 flex-1">
                    <h1 className="font-extrabold text-xs leading-tight text-white truncate" title={orgName}>
                      {orgName}
                    </h1>
                    <span className="text-[10px] font-semibold text-sky-300 block truncate">
                      Espace Dirigeant
                    </span>
                  </div>
                )}
              </div>

              {!isCollapsed && (
                <button
                  type="button"
                  onClick={toggleCollapse}
                  title="Réduire le menu"
                  className="p-1.5 text-slate-400 hover:text-white hover:bg-white/10 rounded-xl transition cursor-pointer shrink-0 ml-1"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
              )}
            </div>

            {isCollapsed && (
              <button
                type="button"
                onClick={toggleCollapse}
                title="Déplier le menu"
                className="w-8 h-8 flex items-center justify-center text-slate-400 hover:text-white bg-white/10 hover:bg-white/15 rounded-xl transition cursor-pointer"
              >
                <ChevronRight className="w-4 h-4" />
              </button>
            )}

            {/* Code Établissement unique + Plan Actif (zéro doublon) */}
            {!isCollapsed ? (
              <div className="space-y-2">
                <button
                  type="button"
                  onClick={handleCopyCode}
                  title="Cliquer pour copier le code établissement d'enrôlement"
                  className="w-full bg-white/[0.06] hover:bg-white/[0.1] rounded-xl px-3 py-2 flex items-center justify-between border border-white/10 transition cursor-pointer"
                >
                  <span className="font-mono text-[11px] font-black text-amber-300 tracking-wider truncate">
                    {orgCode}
                  </span>
                  <span className="text-[10px] font-bold text-slate-300 flex items-center gap-1 shrink-0 ml-2">
                    {copiedCode ? <Check className="w-3 h-3 text-emerald-400" /> : <Copy className="w-3 h-3" />}
                    <span>{copiedCode ? 'Copié' : 'Copier'}</span>
                  </span>
                </button>

                {planBadge && (
                  <Link
                    href="/parametres?tab=abonnement"
                    className="block w-full text-center px-2.5 py-1.5 rounded-xl bg-blue-500/15 hover:bg-blue-500/25 border border-blue-400/25 text-[10px] font-extrabold text-sky-200 transition truncate"
                    title="Gérer votre forfait d'effectif"
                  >
                    {planBadge} &rarr;
                  </Link>
                )}
              </div>
            ) : (
              <button
                type="button"
                onClick={handleCopyCode}
                title={`Code Établissement : ${orgCode} (Copier)`}
                className="w-10 h-8 flex items-center justify-center bg-white/10 hover:bg-white/15 rounded-xl text-amber-300 text-xs font-mono font-bold transition cursor-pointer"
              >
                {copiedCode ? <Check className="w-4 h-4 text-emerald-400" /> : <Copy className="w-3.5 h-3.5" />}
              </button>
            )}
          </div>

          {/* Navigation Principale */}
          <div className="p-3">
            {!isCollapsed && (
              <span className="px-3 text-[10px] uppercase font-extrabold tracking-wider text-slate-400/80 block mb-1.5">
                Pilotage &amp; Opérations
              </span>
            )}
            <nav className="space-y-1 text-xs font-medium">
              {OP_ITEMS.map((item) => {
                const Icon = item.icon;
                const isActive = pathname === item.href;
                return (
                  <Link
                    key={item.href}
                    href={item.href}
                    title={item.label}
                    className={`w-full flex items-center rounded-2xl transition group relative cursor-pointer ${
                      isCollapsed ? 'justify-center p-3' : 'space-x-3 px-3 py-2.5'
                    } ${
                      isActive
                        ? 'bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] text-white font-bold shadow-md shadow-blue-600/25'
                        : 'text-slate-300 hover:text-white hover:bg-white/5'
                    }`}
                  >
                    <Icon className="w-4 h-4 shrink-0" />
                    {!isCollapsed && <span className="truncate">{item.label}</span>}
                    {item.href === '/justifications' && pendingJustifCount > 0 ? (
                      isCollapsed ? (
                        <span className="absolute top-2 right-2 w-2 h-2 rounded-full bg-amber-400 animate-pulse" />
                      ) : (
                        <span className="ml-auto bg-amber-400 text-slate-950 font-black text-[10px] px-1.5 py-0.5 rounded-full">
                          {pendingJustifCount}
                        </span>
                      )
                    ) : null}

                    {isCollapsed && (
                      <span className="absolute left-full ml-3 px-2.5 py-1 bg-[#0B1224] text-white text-xs font-bold rounded-lg shadow-xl opacity-0 group-hover:opacity-100 pointer-events-none transition whitespace-nowrap z-50 border border-white/15">
                        {item.label}
                      </span>
                    )}
                  </Link>
                );
              })}
            </nav>

            {/* Gouvernance & Paramètres */}
            <Suspense fallback={<div className="h-12" />}>
              <SettingsNavSection isSettingsActive={isSettingsActive} isCollapsed={isCollapsed} />
            </Suspense>

            {/* Apps Mobiles & Outils */}
            <div className={`mt-4 pt-3 border-t border-white/10 space-y-1 text-xs`}>
              {!isCollapsed && (
                <span className="px-3 text-[10px] uppercase font-extrabold tracking-wider text-slate-400/80 block mb-1">
                  Mobilité &amp; Support
                </span>
              )}

              <Link
                href="/apk"
                title="Télécharger les applications Android APK"
                className={`w-full flex items-center ${isCollapsed ? 'justify-center p-3' : 'space-x-3 px-3 py-2'} rounded-xl transition group relative text-emerald-300 hover:text-emerald-200 hover:bg-white/5 font-bold`}
              >
                <Download className="w-4 h-4 shrink-0" />
                {!isCollapsed && <span className="truncate">Apps Android (APK)</span>}
              </Link>

              <Link
                href="/gerant"
                title="Mode Mobile Gérant"
                className={`w-full flex items-center ${isCollapsed ? 'justify-center p-3' : 'space-x-3 px-3 py-2'} rounded-xl transition group relative ${
                  pathname === '/gerant' ? 'bg-white/10 text-white font-bold' : 'text-slate-400 hover:text-white hover:bg-white/5'
                }`}
              >
                <Smartphone className="w-4 h-4 shrink-0" />
                {!isCollapsed && <span className="truncate">Mode Mobile Gérant</span>}
              </Link>

              <Link
                href="/a-propos"
                title="À propos • BAROUBA GROUP"
                className={`w-full flex items-center ${isCollapsed ? 'justify-center p-3' : 'justify-between px-3 py-2'} rounded-xl transition group relative ${
                  pathname === '/a-propos' ? 'bg-amber-500/20 text-amber-200 font-bold' : 'text-slate-400 hover:text-white hover:bg-white/5'
                }`}
              >
                <div className="flex items-center space-x-3">
                  <Info className="w-4 h-4 shrink-0" />
                  {!isCollapsed && <span>À propos</span>}
                </div>
                {!isCollapsed && (
                  <span className="text-[9px] px-1.5 py-0.5 rounded-full bg-white/10 text-amber-300 font-bold">
                    Éditeur
                  </span>
                )}
              </Link>
            </div>
          </div>
        </div>

        {/* Pied de Sidebar Watillo */}
        <div className={`p-4 border-t border-white/10 ${isCollapsed ? 'flex flex-col items-center gap-3' : 'space-y-3'}`}>
          {!isCollapsed ? (
            <>
              <div className="flex items-center justify-between text-[11px] px-1">
                <div className="flex items-center gap-2 font-black text-white">
                  <WatilloLogo className="w-4 h-4" color="#FFFFFF" accentColor="#10B981" />
                  <span>Watillo Enterprise</span>
                </div>
                <span className="flex items-center gap-1 text-[10px] font-bold text-emerald-400">
                  <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                  En ligne
                </span>
              </div>

              <button
                type="button"
                onClick={handleLogout}
                className="w-full flex items-center justify-center space-x-2 px-3 py-2 rounded-xl bg-rose-500/10 hover:bg-rose-500/20 text-rose-300 text-xs font-bold transition cursor-pointer border border-rose-500/20"
              >
                <LogOut className="w-3.5 h-3.5" />
                <span>Déconnexion</span>
              </button>
            </>
          ) : (
            <button
              type="button"
              onClick={handleLogout}
              title="Déconnexion"
              className="w-10 h-10 flex items-center justify-center text-rose-300 hover:bg-rose-500/15 rounded-xl transition cursor-pointer"
            >
              <LogOut className="w-4 h-4" />
            </button>
          )}
        </div>
      </aside>

      {/* 2. BARRE SUPÉRIEURE MOBILE UNIQUE */}
      <header className="md:hidden sticky top-0 z-40 w-full bg-[#0B1224]/95 backdrop-blur-md text-white border-b border-white/10 px-4 py-3 flex items-center justify-between shrink-0 select-none">
        <div className="flex items-center space-x-2.5 min-w-0">
          {orgLogo ? (
            <img
              src={orgLogo}
              alt={orgName}
              className="w-8 h-8 rounded-xl object-cover shrink-0 border border-white/20 bg-white"
            />
          ) : (
            <div className="w-8 h-8 rounded-xl bg-gradient-to-br from-[#1D4ED8] to-[#2563EB] flex items-center justify-center text-white text-xs font-black shrink-0">
              {orgInitials}
            </div>
          )}
          <div className="min-w-0">
            <div className="flex items-center gap-1.5">
              <span className="font-extrabold text-sm text-white truncate max-w-[170px]">{orgName}</span>
              <span className="w-1.5 h-1.5 rounded-full bg-emerald-400 shrink-0" />
            </div>
            <span className="text-[10px] font-mono text-amber-300 font-semibold block truncate">{orgCode}</span>
          </div>
        </div>

        <div className="flex items-center space-x-2">
          {pendingJustifCount > 0 && (
            <Link
              href="/justifications"
              className="relative p-2 bg-white/10 text-amber-300 rounded-xl hover:bg-white/15 transition"
              title={`${pendingJustifCount} justification(s) en attente`}
            >
              <ClipboardCheck className="w-4 h-4" />
              <span className="absolute -top-1 -right-1 w-4 h-4 bg-amber-400 text-slate-950 font-black text-[9px] rounded-full flex items-center justify-center">
                {pendingJustifCount}
              </span>
            </Link>
          )}

          <button
            type="button"
            onClick={() => setIsMobileMenuOpen((prev) => !prev)}
            className="p-2 bg-white/10 hover:bg-white/15 text-slate-200 hover:text-white rounded-xl transition cursor-pointer active:scale-95"
            aria-label="Menu principal"
          >
            {isMobileMenuOpen ? <X className="w-5 h-5 text-amber-300" /> : <Menu className="w-5 h-5" />}
          </button>
        </div>
      </header>

      {/* TIROIR COULISSANT MOBILE */}
      {isMobileMenuOpen && (
        <div className="md:hidden fixed inset-0 z-50 flex">
          <div
            className="fixed inset-0 bg-black/70 backdrop-blur-sm"
            onClick={() => setIsMobileMenuOpen(false)}
          />

          <div className="relative ml-auto w-4/5 max-w-xs bg-[#0B1224] border-l border-white/10 h-full flex flex-col justify-between p-5 z-10 shadow-2xl">
            <div className="space-y-5 overflow-y-auto">
              <div className="flex items-center justify-between pb-4 border-b border-white/10">
                <div className="flex items-center space-x-2.5 min-w-0">
                  <div className="w-9 h-9 rounded-xl bg-[#1D4ED8] flex items-center justify-center text-white font-black text-xs shrink-0">
                    {orgInitials}
                  </div>
                  <div className="min-w-0">
                    <h3 className="font-extrabold text-sm text-white truncate max-w-[150px]">{orgName}</h3>
                    <span className="text-[10px] font-mono text-amber-300 block truncate">{orgCode}</span>
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => setIsMobileMenuOpen(false)}
                  className="p-1.5 text-slate-400 hover:text-white rounded-xl bg-white/10"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-1">
                <div className="px-2 pb-1 text-[10px] font-bold uppercase tracking-wider text-slate-400">
                  Pilotage &amp; Opérations
                </div>
                {OP_ITEMS.map((item) => {
                  const Icon = item.icon;
                  const isActive = pathname === item.href;
                  return (
                    <Link
                      key={item.href}
                      href={item.href}
                      onClick={() => setIsMobileMenuOpen(false)}
                      className={`flex items-center justify-between px-3.5 py-2.5 rounded-xl text-xs font-bold transition ${
                        isActive ? 'bg-[#1D4ED8] text-white' : 'text-slate-300 hover:bg-white/10 hover:text-white'
                      }`}
                    >
                      <div className="flex items-center space-x-3">
                        <Icon className="w-4 h-4" />
                        <span>{item.label}</span>
                      </div>
                      {item.href === '/justifications' && pendingJustifCount > 0 && (
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-black bg-amber-400 text-slate-950">
                          {pendingJustifCount}
                        </span>
                      )}
                    </Link>
                  );
                })}
              </div>

              <div className="space-y-1 pt-2 border-t border-white/10">
                <div className="px-2 pb-1 text-[10px] font-bold uppercase tracking-wider text-slate-400">
                  Gouvernance &amp; Mobilité
                </div>
                <Link
                  href="/parametres?tab=general"
                  onClick={() => setIsMobileMenuOpen(false)}
                  className="flex items-center space-x-3 px-3.5 py-2.5 rounded-xl text-xs font-bold text-slate-300 hover:bg-white/10 hover:text-white transition"
                >
                  <Settings className="w-4 h-4" />
                  <span>Paramètres &amp; Quotas</span>
                </Link>
                <Link
                  href="/apk"
                  onClick={() => setIsMobileMenuOpen(false)}
                  className="flex items-center space-x-3 px-3.5 py-2.5 rounded-xl text-xs font-bold text-emerald-300 hover:bg-white/10 transition"
                >
                  <Download className="w-4 h-4" />
                  <span>Apps Android (APK)</span>
                </Link>
                <Link
                  href="/gerant"
                  onClick={() => setIsMobileMenuOpen(false)}
                  className="flex items-center space-x-3 px-3.5 py-2.5 rounded-xl text-xs font-bold text-slate-300 hover:bg-white/10 hover:text-white transition"
                >
                  <Smartphone className="w-4 h-4" />
                  <span>Mode Mobile Gérant</span>
                </Link>
                <button
                  type="button"
                  onClick={handleOtaUpdate}
                  className="w-full flex items-center space-x-3 px-3.5 py-2.5 rounded-xl text-xs font-bold text-slate-300 hover:bg-white/10 hover:text-white transition cursor-pointer text-left"
                >
                  <RefreshCw className="w-4 h-4 text-sky-400" />
                  <span>Actualiser l’espace</span>
                </button>
                <Link
                  href="/a-propos"
                  onClick={() => setIsMobileMenuOpen(false)}
                  className="flex items-center space-x-3 px-3.5 py-2.5 rounded-xl text-xs font-bold text-slate-300 hover:bg-white/10 hover:text-white transition"
                >
                  <Info className="w-4 h-4" />
                  <span>À propos</span>
                </Link>
              </div>
            </div>

            <div className="pt-4 border-t border-white/10">
              <button
                type="button"
                onClick={() => {
                  setIsMobileMenuOpen(false);
                  handleLogout();
                }}
                className="w-full flex items-center justify-center space-x-2 p-3 rounded-xl bg-rose-500/15 hover:bg-rose-500/25 text-rose-300 text-xs font-bold transition cursor-pointer"
              >
                <LogOut className="w-4 h-4" />
                <span>Déconnexion</span>
              </button>
            </div>
          </div>
        </div>
      )}

      {/* 3. BARRE DE NAVIGATION INFÉRIEURE MOBILE */}
      <nav className="md:hidden fixed bottom-0 left-0 right-0 z-40 bg-[#0B1224]/95 backdrop-blur-md border-t border-white/10 px-2 py-1.5 flex items-center justify-around select-none shadow-lg">
        <Link
          href="/dashboard"
          className={`flex flex-col items-center py-1 px-3 rounded-2xl transition ${
            pathname === '/dashboard' ? 'text-sky-400 font-extrabold' : 'text-slate-400 hover:text-white'
          }`}
        >
          <PieChart className="w-5 h-5 mb-0.5" />
          <span className="text-[10px]">Cockpit</span>
        </Link>

        <Link
          href="/pointages"
          className={`flex flex-col items-center py-1 px-3 rounded-2xl transition ${
            pathname === '/pointages' ? 'text-sky-400 font-extrabold' : 'text-slate-400 hover:text-white'
          }`}
        >
          <ClipboardList className="w-5 h-5 mb-0.5" />
          <span className="text-[10px]">Pointages</span>
        </Link>

        <Link
          href="/employes"
          className={`flex flex-col items-center py-1 px-3 rounded-2xl transition ${
            pathname === '/employes' ? 'text-sky-400 font-extrabold' : 'text-slate-400 hover:text-white'
          }`}
        >
          <Users className="w-5 h-5 mb-0.5" />
          <span className="text-[10px]">Équipe</span>
        </Link>

        <Link
          href="/justifications"
          className={`flex flex-col items-center py-1 px-3 rounded-2xl relative transition ${
            pathname === '/justifications' ? 'text-sky-400 font-extrabold' : 'text-slate-400 hover:text-white'
          }`}
        >
          <ClipboardCheck className="w-5 h-5 mb-0.5" />
          <span className="text-[10px]">Justifs</span>
          {pendingJustifCount > 0 && (
            <span className="absolute top-1 right-2 w-2 h-2 rounded-full bg-amber-400" />
          )}
        </Link>

        <Link
          href="/parametres"
          className={`flex flex-col items-center py-1 px-3 rounded-2xl transition ${
            pathname.startsWith('/parametres') ? 'text-sky-400 font-extrabold' : 'text-slate-400 hover:text-white'
          }`}
        >
          <Settings className="w-5 h-5 mb-0.5" />
          <span className="text-[10px]">Paramètres</span>
        </Link>
      </nav>
    </>
  );
}
