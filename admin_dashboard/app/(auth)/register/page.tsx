'use client';

import { Suspense, useMemo, useState } from 'react';
import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { createClient } from '@/lib/supabase/client';
import {
  generateCanonicalOrgCode,
  hashPasswordSha256,
  isValidEmail,
  normalizeEmail,
  validatePasswordStrength,
} from '@/lib/auth-crypto';
import {
  planFromParamOrRange,
  PLANS_LIST,
  type EmployeeRange,
} from '@/lib/plans';
import { WatilloLogo } from '@/components/watillo-logo';
import {
  ArrowRight,
  Building2,
  Check,
  CheckCircle2,
  Eye,
  EyeOff,
  Layers,
  Lock,
  Mail,
  Phone,
  RefreshCw,
  ShieldCheck,
  User,
} from 'lucide-react';

function resolveDefaultCityCoords(cityName: string): { lat: number; lon: number } {
  const c = cityName.trim().toLowerCase();
  if (c.includes('bobo')) return { lat: 11.17715, lon: -4.2979 };
  if (c.includes('koudougou')) return { lat: 12.2526, lon: -2.3627 };
  if (c.includes('abidjan')) return { lat: 5.35995, lon: -4.00826 };
  if (c.includes('dakar')) return { lat: 14.71668, lon: -17.46769 };
  return { lat: 12.371427, lon: -1.519661 };
}

function RegisterContent() {
  const searchParams = useSearchParams();
  const initialPlan = planFromParamOrRange(searchParams.get('plan'));

  const [companyName, setCompanyName] = useState('');
  const [customOrgCode, setCustomOrgCode] = useState('');
  const [hasManuallyEditedCode, setHasManuallyEditedCode] = useState(false);
  const [sector, setSector] = useState('Services & Entreprise');
  const [city, setCity] = useState('Ouagadougou');
  const [country, setCountry] = useState('Burkina Faso');

  const [managerName, setManagerName] = useState('');
  const [email, setEmail] = useState('');
  const [phone, setPhone] = useState('+226 ');
  const [password, setPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [showConfirmPassword, setShowConfirmPassword] = useState(false);
  const [employeeRange, setEmployeeRange] = useState<EmployeeRange>(initialPlan.range);

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const pwCheck = useMemo(() => validatePasswordStrength(password), [password]);
  const passwordsMatch = confirmPassword.length > 0 && password === confirmPassword;
  const passwordMismatch = confirmPassword.length > 0 && password !== confirmPassword;
  const selectedPlan = useMemo(() => planFromParamOrRange(employeeRange), [employeeRange]);

  const activeOrgCode = useMemo(() => {
    if (customOrgCode) return customOrgCode;
    return generateCanonicalOrgCode(companyName || 'WATILLO');
  }, [customOrgCode, companyName]);

  const handleCompanyNameChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    const val = e.target.value;
    setCompanyName(val);
    if (!hasManuallyEditedCode) {
      setCustomOrgCode(generateCanonicalOrgCode(val));
    }
  };

  const handleRegenerateCode = () => {
    setCustomOrgCode(generateCanonicalOrgCode(companyName));
    setHasManuallyEditedCode(false);
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);

    const cleanCompany = companyName.trim();
    const cleanManager = managerName.trim();
    const cleanEmail = normalizeEmail(email);
    const cleanPhone = phone.trim();
    const cleanCode = activeOrgCode.trim().toUpperCase();

    if (cleanCompany.length < 2) {
      setError('Veuillez saisir le nom officiel de votre entreprise (2 caractères minimum).');
      return;
    }
    if (cleanCode.length < 5) {
      setError('Le code entreprise doit contenir au moins 5 caractères.');
      return;
    }
    if (cleanManager.length < 2) {
      setError('Veuillez saisir le nom et prénom du responsable.');
      return;
    }
    if (!isValidEmail(cleanEmail)) {
      setError('Veuillez saisir une adresse email professionnelle valide.');
      return;
    }
    if (cleanPhone.replace(/\D/g, '').length < 8) {
      setError('Veuillez saisir un numéro WhatsApp / téléphone valide (au moins 8 chiffres).');
      return;
    }
    if (!pwCheck.isValid) {
      setError(
        'Le mot de passe doit contenir au moins 8 caractères, incluant au moins une lettre et un chiffre ou symbole.'
      );
      return;
    }
    if (password !== confirmPassword) {
      setError('Les deux mots de passe ne correspondent pas. Veuillez vérifier votre saisie.');
      return;
    }

    setLoading(true);
    try {
      const supabase = createClient();

      const { data: existingOrgs, error: checkErr } = await supabase
        .from('pointage_organizations')
        .select('id, org_code, security_config');

      if (checkErr) {
        throw new Error('Impossible de joindre le serveur pour vérifier vos identifiants.');
      }

      const duplicateEmail = (existingOrgs || []).find(
        (o: any) => normalizeEmail(o.security_config?.manager_email || '') === cleanEmail
      );
      if (duplicateEmail) {
        setError(
          'Un espace entreprise existe déjà avec cet email professionnel. Connectez-vous ou utilisez une autre adresse.'
        );
        setLoading(false);
        return;
      }

      const duplicateCode = (existingOrgs || []).find(
        (o: any) => (o.org_code || '').trim().toUpperCase() === cleanCode
      );
      const finalCode = duplicateCode ? generateCanonicalOrgCode(cleanCompany) : cleanCode;

      try {
        await supabase.auth.signUp({
          email: cleanEmail,
          password,
          options: {
            data: {
              full_name: cleanManager,
              org_code: finalCode,
              company_name: cleanCompany,
            },
          },
        });
      } catch {}

      const passwordHash = await hashPasswordSha256(password, finalCode);
      const trialEndsAt = new Date(Date.now() + 14 * 24 * 60 * 60 * 1000).toISOString();
      const coords = resolveDefaultCityCoords(city);

      const securityConfig = {
        manager_name: cleanManager,
        manager_email: cleanEmail,
        manager_password_hash: passwordHash,
        manager_phone: cleanPhone,
        sector_profile: sector.includes('Éducation') ? 'SCHOOL' : 'ENTERPRISE',
        business_sector: sector,
        city: city.trim() || 'Ouagadougou',
        country: country.trim() || 'Burkina Faso',
        employee_range: selectedPlan.range,
        subscription_plan: selectedPlan.id,
        max_employees: selectedPlan.maxEmployees,
        trial_active: true,
        trial_ends_at: trialEndsAt,
        require_biometrics: true,
        require_face_on_punch: true,
        require_selfie: false,
        require_face_on_colleague_assist: true,
        require_device_binding: true,
        require_wifi_bssid: false,
        allow_offline: true,
        hard_block_mock_gps: true,
        grace_delay_minutes: 10,
        admission_policy: 'STRICT',
        support_contact: cleanPhone || 'contact@baroubagroup.com',
      };

      const { data: insertedOrg, error: orgErr } = await supabase
        .from('pointage_organizations')
        .insert([
          {
            name: cleanCompany,
            org_code: finalCode,
            city: city.trim() || 'Ouagadougou',
            country: country.trim() || 'Burkina Faso',
            latitude: coords.lat,
            longitude: coords.lon,
            created_at: new Date().toISOString(),
            security_config: securityConfig,
          },
        ])
        .select()
        .single();

      if (orgErr || !insertedOrg?.id) {
        throw new Error(orgErr?.message || 'Erreur lors de la création de votre espace entreprise.');
      }

      const orgId = insertedOrg.id as string;

      await Promise.all([
        supabase.from('pointage_establishments').insert([
          {
            org_id: orgId,
            name: `Siège Principal - ${cleanCompany}`,
            city: city.trim() || 'Ouagadougou',
            latitude: coords.lat,
            longitude: coords.lon,
            radius_meters: 80,
            elastic_radius_meters: 150,
            is_active: true,
          },
        ]),
        supabase.from('pointage_schedules').insert([
          {
            org_id: orgId,
            name: 'Horaire Standard',
            category: 'Fractionné',
            working_days: [1, 2, 3, 4, 5],
            morning_start: '08:00:00',
            morning_end: '12:30:00',
            lunch_start: '12:30:00',
            lunch_end: '14:00:00',
            afternoon_start: '14:00:00',
            afternoon_end: '17:30:00',
            tolerance_minutes: 10,
            weekly_hours: 40,
            is_active: true,
          },
        ]),
      ]);

      await fetch('/api/audit/log', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          org_id: orgId,
          org_code: finalCode,
          event_type: 'ORG_REGISTERED',
          severity: 'INFO',
          actor_name: cleanManager,
          actor_identifier: cleanEmail,
          details: {
            org_name: cleanCompany,
            plan: selectedPlan.id,
            max_employees: selectedPlan.maxEmployees,
          },
        }),
      }).catch(() => {});

      if (typeof window !== 'undefined') {
        localStorage.removeItem('pointage_org_logo');
        localStorage.setItem('pointage_org_id', orgId);
        localStorage.setItem('pointage_org_name', cleanCompany);
        localStorage.setItem('pointage_org_code', finalCode);
        localStorage.setItem('pointage_manager_name', cleanManager);
        localStorage.setItem('pointage_manager_email', cleanEmail);
        localStorage.setItem('pointage_manager_phone', cleanPhone);
        localStorage.setItem('pointage_trial_ends_at', trialEndsAt);
        localStorage.setItem('pointage_subscription_plan', selectedPlan.id);
        localStorage.setItem('pointage_security_config', JSON.stringify(securityConfig));
        window.dispatchEvent(new Event('pointage_org_updated'));
      }

      document.cookie = `pointage_active_org_id=${orgId}; path=/; max-age=86400; SameSite=Lax`;
      document.cookie = `pointage_active_org_code=${encodeURIComponent(finalCode)}; path=/; max-age=86400; SameSite=Lax`;
      document.cookie = 'pointage_manager_session=manager_authenticated; path=/; max-age=86400; SameSite=Lax';

      window.location.href = '/dashboard?onboarding=success';
    } catch (err: any) {
      setError(err?.message || 'Une erreur est survenue lors de la création du compte.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-[#F4F7FD] text-slate-900 flex items-center justify-center p-4 sm:p-6 lg:p-10 font-sans">
      <div className="w-full max-w-6xl rounded-[32px] overflow-hidden bg-white border border-slate-200/90 shadow-2xl shadow-blue-950/10 grid grid-cols-1 lg:grid-cols-12">
        {/* PANNEAU GAUCHE : IDENTITÉ INSTITUTIONNELLE WATILLO */}
        <aside className="lg:col-span-4 bg-gradient-to-b from-[#0B1224] via-[#10265E] to-[#1D4ED8] text-white p-7 sm:p-9 flex flex-col justify-between relative overflow-hidden">
          <div className="pointer-events-none absolute -right-24 -bottom-16 opacity-[0.07]">
            <WatilloLogo className="w-80 h-80" color="#FFFFFF" accentColor="#10B981" />
          </div>

          <div className="space-y-8 relative z-10">
            <Link href="/" className="inline-flex items-center gap-3 group">
              <div className="w-11 h-11 rounded-2xl bg-white/15 border border-white/25 backdrop-blur-md flex items-center justify-center shadow-sm group-hover:scale-105 transition">
                <WatilloLogo className="w-7 h-7" color="#FFFFFF" accentColor="#10B981" />
              </div>
              <span className="font-black text-lg tracking-tight text-white flex items-center gap-2">
                Watillo
                <span className="text-[10px] font-extrabold px-2 py-0.5 rounded-full bg-white/15 text-sky-200 border border-white/25">
                  Enterprise
                </span>
              </span>
            </Link>

            <div className="space-y-3">
              <span className="inline-block px-3 py-1 rounded-full bg-emerald-400/20 border border-emerald-400/40 text-emerald-300 text-[11px] font-extrabold">
                Essai 14 jours gratuit • Sans carte bancaire
              </span>
              <h2 className="text-2xl sm:text-[1.7rem] font-black leading-tight tracking-tight">
                Votre entreprise prête en moins de 5 minutes.
              </h2>
              <p className="text-xs sm:text-sm text-blue-100/90 leading-relaxed">
                Un espace privé est créé sur mesure pour votre structure avec votre premier site et vos horaires standards.
              </p>
            </div>

            {/* Récapitulatif dynamique du pack sélectionné */}
            <div className="p-4 rounded-2xl bg-white/10 border border-white/20 backdrop-blur-sm space-y-2">
              <div className="text-[10px] font-extrabold uppercase tracking-wider text-sky-200">
                Forfait sélectionné pour l’essai
              </div>
              <div className="flex items-baseline justify-between gap-2">
                <span className="text-base font-black text-white">{selectedPlan.name}</span>
                <span className="text-sm font-black text-emerald-300">
                  {selectedPlan.priceFcfa.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ' ')} F/mois
                </span>
              </div>
              <p className="text-[11px] text-blue-100">
                {selectedPlan.maxEmployees
                  ? `Jusqu’à ${selectedPlan.maxEmployees} collaborateurs actifs inclus`
                  : 'Collaborateurs illimités inclus'}
              </p>
            </div>

            <div className="space-y-2.5 text-xs text-blue-100 font-semibold">
              <div className="flex items-center gap-2">
                <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0" />
                <span>Toutes les fonctionnalités incluses dès le 1er jour</span>
              </div>
              <div className="flex items-center gap-2">
                <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0" />
                <span>Zéro boîtier à acheter • Apps Watillo &amp; Watillo Gérant</span>
              </div>
              <div className="flex items-center gap-2">
                <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0" />
                <span>Évolution libre de forfait dès que votre équipe grandit</span>
              </div>
            </div>
          </div>

          <div className="pt-8 mt-8 border-t border-white/15 text-[11px] text-blue-200/80 relative z-10">
            © BAROUBA GROUP • Tous droits réservés.
          </div>
        </aside>

        {/* PANNEAU DROIT : FORMULAIRE COMPLET */}
        <main className="lg:col-span-8 p-6 sm:p-10 space-y-6">
          <div className="space-y-1.5">
            <h1 className="text-2xl sm:text-3xl font-black text-slate-900 tracking-tight">
              Créer votre compte Entreprise
            </h1>
            <p className="text-xs sm:text-sm text-slate-500">
              Renseignez les informations de votre organisation et vos identifiants d’accès.
            </p>
          </div>

          {error && (
            <div
              role="alert"
              className="p-4 rounded-2xl bg-rose-50 border border-rose-200 text-rose-700 text-xs font-bold animate-fadeIn"
            >
              {error}
            </div>
          )}

          <form onSubmit={handleSubmit} className="space-y-6" noValidate>
            {/* SECTION 1 : IDENTITÉ ENTREPRISE */}
            <div className="space-y-4">
              <span className="text-xs font-black uppercase tracking-wider text-[#1D4ED8] flex items-center gap-1.5">
                <Building2 className="w-4 h-4" />
                <span>1. Identité de votre organisation</span>
              </span>

              <div>
                <label htmlFor="reg-company" className="block text-xs font-bold text-slate-700 mb-1.5">
                  Nom officiel de l’entreprise ou établissement <span className="text-rose-500">*</span>
                </label>
                <input
                  id="reg-company"
                  type="text"
                  required
                  value={companyName}
                  onChange={handleCompanyNameChange}
                  placeholder="Ex: Barouba Group, SLBTP, Clinique de l'Espoir..."
                  className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 focus:border-[#1D4ED8] rounded-2xl px-4 py-3 text-xs sm:text-sm text-slate-900 placeholder-slate-400 focus:outline-none focus:ring-4 focus:ring-blue-500/10 transition font-semibold"
                />
              </div>

              <div className="p-4 rounded-2xl bg-[#F4F7FD] border border-blue-200/80 space-y-2">
                <div className="flex items-center justify-between gap-2">
                  <label
                    htmlFor="reg-org-code"
                    className="text-xs font-bold text-slate-700 flex items-center gap-1.5"
                  >
                    <ShieldCheck className="w-4 h-4 text-[#1D4ED8]" />
                    <span>Code Établissement unique (pour l’application mobile)</span>
                  </label>
                  <button
                    type="button"
                    onClick={handleRegenerateCode}
                    className="text-[11px] text-[#1D4ED8] hover:text-blue-800 flex items-center gap-1 font-bold cursor-pointer"
                  >
                    <RefreshCw className="w-3 h-3" />
                    <span>Régénérer</span>
                  </button>
                </div>
                <input
                  id="reg-org-code"
                  type="text"
                  required
                  value={activeOrgCode}
                  onChange={(e) => {
                    setCustomOrgCode(e.target.value.toUpperCase());
                    setHasManuallyEditedCode(true);
                  }}
                  className="w-full font-mono font-black text-sm text-[#1D4ED8] bg-white border border-blue-200 rounded-xl px-3.5 py-2.5 tracking-wider focus:outline-none focus:border-[#1D4ED8]"
                />
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div>
                  <label htmlFor="reg-sector" className="block text-xs font-bold text-slate-700 mb-1.5">
                    Secteur d’activité
                  </label>
                  <select
                    id="reg-sector"
                    value={sector}
                    onChange={(e) => setSector(e.target.value)}
                    className="w-full bg-[#F8FAFC] border border-slate-200 rounded-2xl px-3.5 py-2.5 text-xs font-semibold text-slate-800 focus:outline-none focus:border-[#1D4ED8] cursor-pointer"
                  >
                    <option value="Services & Entreprise">Services &amp; PME</option>
                    <option value="Commerce & Boutiques">Commerce &amp; Boutiques</option>
                    <option value="BTP & Chantiers">BTP, Mines &amp; Industrie</option>
                    <option value="Santé & Cliniques">Santé &amp; Cliniques</option>
                    <option value="Éducation & Universités">Éducation &amp; Écoles</option>
                    <option value="Sécurité & Gardiennage">Sécurité &amp; Gardiennage</option>
                    <option value="Restauration & Hôtellerie">Restauration &amp; Hôtellerie</option>
                    <option value="Autre">Autre activité</option>
                  </select>
                </div>

                <div>
                  <label htmlFor="reg-city" className="block text-xs font-bold text-slate-700 mb-1.5">
                    Ville principale
                  </label>
                  <input
                    id="reg-city"
                    type="text"
                    value={city}
                    onChange={(e) => setCity(e.target.value)}
                    placeholder="Ouagadougou, Bobo, Abidjan..."
                    className="w-full bg-[#F8FAFC] border border-slate-200 rounded-2xl px-3.5 py-2.5 text-xs font-semibold text-slate-800 placeholder-slate-400 focus:outline-none focus:border-[#1D4ED8]"
                  />
                </div>

                <div>
                  <label htmlFor="reg-country" className="block text-xs font-bold text-slate-700 mb-1.5">
                    Pays
                  </label>
                  <input
                    id="reg-country"
                    type="text"
                    value={country}
                    onChange={(e) => setCountry(e.target.value)}
                    className="w-full bg-[#F8FAFC] border border-slate-200 rounded-2xl px-3.5 py-2.5 text-xs font-semibold text-slate-800 focus:outline-none focus:border-[#1D4ED8]"
                  />
                </div>
              </div>
            </div>

            {/* SECTION 2 : IDENTIFIANTS DU GÉRANT & DOUBLE MOT DE PASSE */}
            <div className="space-y-4 pt-5 border-t border-slate-100">
              <span className="text-xs font-black uppercase tracking-wider text-[#1D4ED8] flex items-center gap-1.5">
                <User className="w-4 h-4" />
                <span>2. Identifiants du dirigeant</span>
              </span>

              <div>
                <label htmlFor="reg-manager" className="block text-xs font-bold text-slate-700 mb-1.5">
                  Nom &amp; Prénom complet <span className="text-rose-500">*</span>
                </label>
                <input
                  id="reg-manager"
                  type="text"
                  required
                  autoComplete="name"
                  value={managerName}
                  onChange={(e) => setManagerName(e.target.value)}
                  placeholder="Ex: Ibrahim Ouédraogo"
                  className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 focus:border-[#1D4ED8] rounded-2xl px-4 py-3 text-xs sm:text-sm text-slate-900 placeholder-slate-400 focus:outline-none focus:ring-4 focus:ring-blue-500/10 font-semibold"
                />
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label htmlFor="reg-email" className="block text-xs font-bold text-slate-700 mb-1.5">
                    Email professionnel (identifiant) <span className="text-rose-500">*</span>
                  </label>
                  <div className="relative">
                    <Mail className="w-4 h-4 text-slate-400 absolute left-3.5 top-3" />
                    <input
                      id="reg-email"
                      type="email"
                      required
                      autoComplete="email"
                      value={email}
                      onChange={(e) => setEmail(e.target.value)}
                      placeholder="direction@baroubagroup.com"
                      className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 focus:border-[#1D4ED8] rounded-2xl pl-10 pr-4 py-2.5 text-xs sm:text-sm text-slate-900 placeholder-slate-400 focus:outline-none focus:ring-4 focus:ring-blue-500/10 font-semibold"
                    />
                  </div>
                </div>

                <div>
                  <label htmlFor="reg-phone" className="block text-xs font-bold text-slate-700 mb-1.5">
                    Numéro WhatsApp / Téléphone <span className="text-rose-500">*</span>
                  </label>
                  <div className="relative">
                    <Phone className="w-4 h-4 text-slate-400 absolute left-3.5 top-3" />
                    <input
                      id="reg-phone"
                      type="tel"
                      required
                      autoComplete="tel"
                      value={phone}
                      onChange={(e) => setPhone(e.target.value)}
                      placeholder="+226 70 00 00 00"
                      className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 focus:border-[#1D4ED8] rounded-2xl pl-10 pr-4 py-2.5 text-xs sm:text-sm text-slate-900 placeholder-slate-400 focus:outline-none focus:ring-4 focus:ring-blue-500/10 font-semibold"
                    />
                  </div>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label htmlFor="reg-password" className="block text-xs font-bold text-slate-700 mb-1.5">
                    Mot de passe (8 caractères min.) <span className="text-rose-500">*</span>
                  </label>
                  <div className="relative">
                    <Lock className="w-4 h-4 text-slate-400 absolute left-3.5 top-3" />
                    <input
                      id="reg-password"
                      type={showPassword ? 'text' : 'password'}
                      required
                      autoComplete="new-password"
                      value={password}
                      onChange={(e) => setPassword(e.target.value)}
                      placeholder="Minimum 8 caractères"
                      className="w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border border-slate-200 focus:border-[#1D4ED8] rounded-2xl pl-10 pr-10 py-2.5 text-xs sm:text-sm text-slate-900 placeholder-slate-400 focus:outline-none focus:ring-4 focus:ring-blue-500/10 font-semibold"
                    />
                    <button
                      type="button"
                      onClick={() => setShowPassword((v) => !v)}
                      aria-label={showPassword ? 'Masquer le mot de passe' : 'Afficher le mot de passe'}
                      className="absolute right-3 top-2.5 text-slate-400 hover:text-slate-700 cursor-pointer"
                    >
                      {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                    </button>
                  </div>
                </div>

                <div>
                  <label
                    htmlFor="reg-confirm-password"
                    className="block text-xs font-bold text-slate-700 mb-1.5"
                  >
                    Confirmer le mot de passe <span className="text-rose-500">*</span>
                  </label>
                  <div className="relative">
                    <Lock className="w-4 h-4 text-slate-400 absolute left-3.5 top-3" />
                    <input
                      id="reg-confirm-password"
                      type={showConfirmPassword ? 'text' : 'password'}
                      required
                      autoComplete="new-password"
                      value={confirmPassword}
                      onChange={(e) => setConfirmPassword(e.target.value)}
                      placeholder="Retapez le mot de passe"
                      className={`w-full bg-[#F8FAFC] hover:bg-white focus:bg-white border rounded-2xl pl-10 pr-10 py-2.5 text-xs sm:text-sm text-slate-900 placeholder-slate-400 focus:outline-none focus:ring-4 font-semibold ${
                        passwordMismatch
                          ? 'border-rose-400 focus:border-rose-500 focus:ring-rose-500/10'
                          : passwordsMatch
                            ? 'border-emerald-400 focus:border-emerald-500 focus:ring-emerald-500/10'
                            : 'border-slate-200 focus:border-[#1D4ED8] focus:ring-blue-500/10'
                      }`}
                    />
                    <button
                      type="button"
                      onClick={() => setShowConfirmPassword((v) => !v)}
                      aria-label={
                        showConfirmPassword ? 'Masquer la confirmation' : 'Afficher la confirmation'
                      }
                      className="absolute right-3 top-2.5 text-slate-400 hover:text-slate-700 cursor-pointer"
                    >
                      {showConfirmPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                    </button>
                  </div>
                  {passwordMismatch && (
                    <p className="text-[11px] font-bold text-rose-600 mt-1">
                      Les deux mots de passe ne correspondent pas.
                    </p>
                  )}
                  {passwordsMatch && (
                    <p className="text-[11px] font-bold text-emerald-700 mt-1 flex items-center gap-1">
                      <CheckCircle2 className="w-3.5 h-3.5" />
                      <span>Mots de passe identiques</span>
                    </p>
                  )}
                </div>
              </div>

              <div className="flex flex-wrap gap-3 text-[11px] font-semibold">
                <span className={`inline-flex items-center gap-1 ${pwCheck.minLength ? 'text-emerald-700' : 'text-slate-500'}`}>
                  <Check className="w-3.5 h-3.5" />8 caractères min.
                </span>
                <span className={`inline-flex items-center gap-1 ${pwCheck.hasLetter ? 'text-emerald-700' : 'text-slate-500'}`}>
                  <Check className="w-3.5 h-3.5" />Au moins 1 lettre
                </span>
                <span className={`inline-flex items-center gap-1 ${pwCheck.hasDigitOrSymbol ? 'text-emerald-700' : 'text-slate-500'}`}>
                  <Check className="w-3.5 h-3.5" />Au moins 1 chiffre ou symbole
                </span>
              </div>
            </div>

            {/* SECTION 3 : PACK & QUOTA */}
            <div className="space-y-3 pt-5 border-t border-slate-100">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-1">
                <span className="text-xs font-black uppercase tracking-wider text-[#1D4ED8] flex items-center gap-1.5">
                  <Layers className="w-4 h-4" />
                  <span>3. Taille de votre effectif</span>
                </span>
                <span className="text-[11px] font-semibold text-slate-500">
                  Mêmes fonctions sur les 3 packs • Seul le plafond d’effectif change
                </span>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
                {PLANS_LIST.map((plan) => {
                  const selected = employeeRange === plan.range;
                  return (
                    <button
                      key={plan.id}
                      type="button"
                      onClick={() => setEmployeeRange(plan.range)}
                      className={`p-3.5 rounded-2xl border text-left transition cursor-pointer ${
                        selected
                          ? 'bg-blue-50/90 border-2 border-[#1D4ED8] shadow-sm'
                          : 'bg-[#F8FAFC] border-slate-200 hover:border-blue-300'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-1">
                        <span className="font-black text-xs text-slate-900">{plan.name}</span>
                        <span
                          className={`text-[10px] font-black px-2 py-0.5 rounded-full ${
                            selected ? 'bg-[#1D4ED8] text-white' : 'bg-slate-200 text-slate-700'
                          }`}
                        >
                          {plan.range}
                        </span>
                      </div>
                      <p className="font-extrabold text-sm text-[#1D4ED8] mt-1">
                        {plan.priceFcfa.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ' ')} F / mois
                      </p>
                      <p className="text-[10px] text-slate-600 mt-0.5 font-medium">
                        {plan.maxEmployees ? `Max ${plan.maxEmployees} collaborateurs` : 'Collaborateurs illimités'}
                      </p>
                    </button>
                  );
                })}
              </div>
            </div>

            <button
              type="submit"
              disabled={loading}
              className="w-full py-4 px-6 rounded-2xl bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] hover:from-blue-700 hover:to-blue-600 text-white font-black text-sm shadow-xl shadow-blue-600/25 transition duration-200 active:scale-[0.99] flex items-center justify-center gap-2 cursor-pointer disabled:opacity-50"
            >
              {loading ? (
                <span>Création de votre espace...</span>
              ) : (
                <>
                  <span>Créer mon compte ({selectedPlan.name}) • 14 jours gratuits</span>
                  <ArrowRight className="w-4 h-4" />
                </>
              )}
            </button>

            <div className="pt-2 flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-xs text-slate-500">
              <span>Déjà client Watillo ?</span>
              <Link href="/login" className="inline-flex items-center gap-1.5 text-[#1D4ED8] hover:underline font-extrabold">
                <span>Se connecter à mon espace</span>
                <ArrowRight className="w-3.5 h-3.5" />
              </Link>
            </div>
          </form>
        </main>
      </div>
    </div>
  );
}

export default function RegisterPage() {
  return (
    <Suspense
      fallback={
        <div className="min-h-screen bg-[#F4F7FD] flex items-center justify-center text-slate-500 text-xs font-bold">
          Chargement du formulaire Watillo...
        </div>
      }
    >
      <RegisterContent />
    </Suspense>
  );
}
