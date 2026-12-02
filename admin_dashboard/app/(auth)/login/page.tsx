'use client';

import { Suspense, useState } from 'react';
import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { createClient } from '@/lib/supabase/client';
import { hashPasswordSha256, isValidEmail, normalizeEmail } from '@/lib/auth-crypto';
import { resolveOrgPlan } from '@/lib/plans';
import { WatilloLogo } from '@/components/watillo-logo';
import { VipPunctualityCard } from '@/components/landing/VipPunctualityCard';
import { ArrowRight, CheckCircle2, Eye, EyeOff, Lock, Mail, ShieldCheck } from 'lucide-react';

function LoginContent() {
  const searchParams = useSearchParams();
  const rawRedirect = searchParams.get('redirect') || '/dashboard';
  const safeRedirect =
    rawRedirect.startsWith('/') && !rawRedirect.startsWith('//') ? rawRedirect : '/dashboard';

  const [identifier, setIdentifier] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError(null);

    const cleanId = normalizeEmail(identifier);
    const cleanPass = password;

    if (!cleanId || !cleanPass) {
      setError('Veuillez renseigner votre email professionnel et votre mot de passe.');
      setLoading(false);
      return;
    }

    if (!isValidEmail(cleanId)) {
      setError('Veuillez saisir une adresse email professionnelle valide (le code entreprise ne sert pas à se connecter).');
      setLoading(false);
      return;
    }

    try {
      const supabase = createClient();

      const { data: orgs, error: fetchErr } = await supabase
        .from('pointage_organizations')
        .select('id, name, org_code, security_config, created_at');

      if (fetchErr) {
        throw new Error('Impossible de joindre le serveur d’authentification.');
      }

      const matchedOrg = (orgs || []).find((o: any) => {
        const mgrEmail = normalizeEmail(o.security_config?.manager_email || '');
        return mgrEmail === cleanId;
      });

      if (!matchedOrg) {
        fetch('/api/audit/log', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            event_type: 'LOGIN_FAILED',
            severity: 'WARNING',
            actor_identifier: cleanId,
            details: { reason: 'Email dirigeant introuvable' },
          }),
        }).catch(() => {});

        setError('Aucun compte dirigeant trouvé pour cet email professionnel.');
        setLoading(false);
        return;
      }

      const sc = matchedOrg.security_config || {};
      let isAuthenticated = false;

      try {
        const { error: authErr } = await supabase.auth.signInWithPassword({
          email: sc.manager_email || cleanId,
          password: cleanPass,
        });
        if (!authErr) isAuthenticated = true;
      } catch {}

      if (!isAuthenticated && sc.manager_password_hash) {
        const expectedHash = await hashPasswordSha256(cleanPass, matchedOrg.org_code || '');
        if (expectedHash === sc.manager_password_hash) {
          isAuthenticated = true;
        }
      }

      if (!isAuthenticated && !sc.manager_password_hash && sc.manager_password && sc.manager_password === cleanPass) {
        isAuthenticated = true;
      }

      if (!isAuthenticated) {
        fetch('/api/audit/log', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            org_id: matchedOrg.id,
            org_code: matchedOrg.org_code,
            event_type: 'LOGIN_FAILED',
            severity: 'CRITICAL',
            actor_name: sc.manager_name || null,
            actor_identifier: cleanId,
            details: { reason: 'Mot de passe incorrect', org_name: matchedOrg.name },
          }),
        }).catch(() => {});

        setError('Mot de passe incorrect pour cet espace entreprise. Veuillez réessayer.');
        setLoading(false);
        return;
      }

      await fetch('/api/audit/log', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          org_id: matchedOrg.id,
          org_code: matchedOrg.org_code,
          event_type: 'LOGIN_SUCCESS',
          severity: 'INFO',
          actor_name: sc.manager_name || 'Dirigeant',
          actor_identifier: sc.manager_email || cleanId,
          details: { org_name: matchedOrg.name },
        }),
      }).catch(() => {});

      const resolved = resolveOrgPlan(sc);

      if (typeof window !== 'undefined') {
        localStorage.setItem('pointage_org_id', matchedOrg.id);
        localStorage.setItem('pointage_org_name', matchedOrg.name);
        localStorage.setItem('pointage_org_code', matchedOrg.org_code);
        localStorage.setItem('pointage_subscription_plan', resolved.plan.id);
        localStorage.setItem('pointage_security_config', JSON.stringify(sc));

        if (sc.manager_name) localStorage.setItem('pointage_manager_name', sc.manager_name);
        else localStorage.removeItem('pointage_manager_name');

        if (sc.manager_email) localStorage.setItem('pointage_manager_email', sc.manager_email);
        else localStorage.removeItem('pointage_manager_email');

        if (sc.org_logo) localStorage.setItem('pointage_org_logo', sc.org_logo);
        else localStorage.removeItem('pointage_org_logo');

        document.cookie = `pointage_active_org_id=${matchedOrg.id}; path=/; max-age=86400; SameSite=Lax`;
        document.cookie = `pointage_active_org_code=${encodeURIComponent(matchedOrg.org_code)}; path=/; max-age=86400; SameSite=Lax`;
        document.cookie = 'pointage_manager_session=manager_authenticated; path=/; max-age=86400; SameSite=Lax';

        window.dispatchEvent(new Event('pointage_org_updated'));
      }

      window.location.href = safeRedirect;
    } catch (err: any) {
      setError(err?.message || 'Erreur de connexion au serveur.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-[#F4F7FD] text-slate-900 flex items-center justify-center p-4 sm:p-6 lg:p-10 font-sans">
      <div className="w-full max-w-5xl rounded-[32px] overflow-hidden bg-white border border-slate-200/90 shadow-2xl shadow-blue-950/10 grid grid-cols-1 lg:grid-cols-12">
        {/* PANNEAU GAUCHE : IDENTITÉ FORTE WATILLO ENTERPRISE */}
        <aside className="lg:col-span-5 bg-gradient-to-br from-[#0B1224] via-[#10265E] to-[#1D4ED8] text-white p-7 sm:p-9 flex flex-col justify-between relative overflow-hidden">
          <div className="pointer-events-none absolute -right-20 -bottom-20 opacity-[0.07]">
            <WatilloLogo className="w-80 h-80" color="#FFFFFF" accentColor="#38BDF8" />
          </div>
          <div className="pointer-events-none absolute top-0 right-0 w-56 h-56 bg-sky-400/15 rounded-full blur-3xl" />

          <div className="space-y-8 relative z-10">
            <Link href="/" className="inline-flex items-center gap-3 group">
              <div className="w-11 h-11 rounded-2xl bg-white/15 border border-white/25 backdrop-blur-md flex items-center justify-center shadow-sm group-hover:scale-105 transition">
                <WatilloLogo className="w-7 h-7" color="#FFFFFF" accentColor="#10B981" animated />
              </div>
              <div>
                <span className="font-black text-lg tracking-tight text-white flex items-center gap-2">
                  Watillo
                  <span className="text-[10px] font-extrabold px-2 py-0.5 rounded-full bg-white/15 text-sky-200 border border-white/25">
                    Enterprise
                  </span>
                </span>
              </div>
            </Link>

            <div className="space-y-3">
              <h2 className="text-2xl sm:text-3xl font-black leading-tight tracking-tight">
                Pilotez la présence de vos équipes avec exactitude.
              </h2>
              <p className="text-xs sm:text-sm text-blue-100/90 leading-relaxed">
                Retrouvez votre cockpit temps réel, vos relevés d’assiduité prêts pour la paie et le classement VIP de votre entreprise.
              </p>
            </div>

            {/* Aperçu signature EMV Watillo */}
            <div className="hidden sm:block">
              <VipPunctualityCard presetKey="Irréprochable" interactiveBareme={false} compact />
            </div>

            <div className="space-y-2.5 text-xs text-blue-100 font-semibold pt-2">
              <div className="flex items-center gap-2">
                <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0" />
                <span>Chaque entreprise accède uniquement à son espace dédié</span>
              </div>
              <div className="flex items-center gap-2">
                <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0" />
                <span>Synchronisation directe avec Watillo &amp; Watillo Gérant Android</span>
              </div>
            </div>
          </div>

          <div className="pt-8 mt-8 border-t border-white/15 text-[11px] text-blue-200/80 relative z-10">
            © BAROUBA GROUP • Tous droits réservés.
          </div>
        </aside>

        {/* PANNEAU DROIT : FORMULAIRE ÉPURÉ */}
        <main className="lg:col-span-7 p-7 sm:p-11 flex flex-col justify-center">
          <div className="max-w-md w-full mx-auto space-y-6">
            <div className="space-y-2">
              <div className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-blue-50 border border-blue-200 text-[11px] font-extrabold text-[#1D4ED8]">
                <ShieldCheck className="w-3.5 h-3.5 text-emerald-600" />
                <span>Accès Direction &amp; RH</span>
              </div>
              <h1 className="text-2xl sm:text-3xl font-black text-slate-900 tracking-tight">
                Connexion Entreprise
              </h1>
              <p className="text-xs sm:text-sm text-slate-500">
                Saisissez vos identifiants pour ouvrir votre tableau de bord Watillo.
              </p>
            </div>

            {error && (
              <div
                role="alert"
                className="p-3.5 rounded-2xl bg-rose-50 border border-rose-200 text-rose-700 text-xs font-bold animate-fadeIn"
              >
                {error}
              </div>
            )}

            <form onSubmit={handleLogin} className="space-y-5">
              <div>
                <label htmlFor="login-id" className="block text-xs font-bold text-slate-700 mb-1.5">
                  Email professionnel
                </label>
                <div className="relative">
                  <Mail className="w-4 h-4 text-slate-400 absolute left-3.5 top-3.5" />
                  <input
                    id="login-id"
                    type="email"
                    required
                    autoComplete="email"
                    value={identifier}
                    onChange={(e) => setIdentifier(e.target.value)}
                    placeholder="Ex: direction@baroubagroup.com"
                    className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 text-slate-900 rounded-2xl pl-10 pr-4 py-3 text-sm font-semibold focus:outline-none focus:border-[#1D4ED8] focus:ring-4 focus:ring-blue-500/10 transition placeholder-slate-400"
                  />
                </div>
              </div>

              <div>
                <label htmlFor="login-password" className="block text-xs font-bold text-slate-700 mb-1.5">
                  Mot de passe
                </label>
                <div className="relative">
                  <Lock className="w-4 h-4 text-slate-400 absolute left-3.5 top-3.5" />
                  <input
                    id="login-password"
                    type={showPassword ? 'text' : 'password'}
                    required
                    autoComplete="current-password"
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    placeholder="••••••••••••"
                    className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 text-slate-900 rounded-2xl pl-10 pr-10 py-3 text-sm font-semibold focus:outline-none focus:border-[#1D4ED8] focus:ring-4 focus:ring-blue-500/10 transition placeholder-slate-400"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPassword((v) => !v)}
                    aria-label={showPassword ? 'Masquer le mot de passe' : 'Afficher le mot de passe'}
                    className="absolute right-3.5 top-3.5 text-slate-400 hover:text-slate-700 cursor-pointer"
                  >
                    {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                  </button>
                </div>
              </div>

              <button
                type="submit"
                disabled={loading}
                className="w-full bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] hover:from-blue-700 hover:to-blue-600 disabled:opacity-50 text-white font-black py-3.5 px-5 rounded-2xl text-sm transition shadow-lg shadow-blue-600/25 flex items-center justify-center gap-2 active:scale-[0.99] cursor-pointer"
              >
                {loading ? (
                  <div className="w-5 h-5 border-2 border-white/30 border-t-white rounded-full animate-spin" />
                ) : (
                  <>
                    <span>Accéder à mon espace</span>
                    <ArrowRight className="w-4 h-4" />
                  </>
                )}
              </button>
            </form>

            <div className="pt-5 border-t border-slate-100 flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-xs">
              <span className="text-slate-500 font-medium">Nouveau sur Watillo ?</span>
              <Link
                href="/register"
                className="inline-flex items-center gap-1.5 font-extrabold text-[#1D4ED8] hover:text-blue-800 transition"
              >
                <span>Créer un compte entreprise (14 jours gratuits)</span>
                <ArrowRight className="w-3.5 h-3.5" />
              </Link>
            </div>
          </div>
        </main>
      </div>
    </div>
  );
}

export default function LoginPage() {
  return (
    <Suspense
      fallback={
        <div className="min-h-screen bg-[#F4F7FD] flex items-center justify-center text-slate-500 text-xs font-bold">
          Chargement Watillo Enterprise...
        </div>
      }
    >
      <LoginContent />
    </Suspense>
  );
}
