'use client';

import { useState } from 'react';
import Link from 'next/link';
import {
  ArrowRight,
  Award,
  Building2,
  Check,
  CheckCircle2,
  ChevronDown,
  Clock,
  Download,
  Lock,
  Quote,
  ShieldCheck,
  Smartphone,
  TrendingUp,
  Wifi,
} from 'lucide-react';
import {
  AWARENESS_SCENARIOS,
  CLIENT_REVIEWS,
  COMPARISON_ROWS,
  FAQS,
  PRICING_PLANS,
  SECTOR_TRANSFORMATIONS,
  SHARED_PLATFORM_FEATURES,
  WHY_TRACK_POINTS,
} from '@/components/landing/landing-data';
import { DemoShowcase } from '@/components/landing/DemoShowcase';
import { RoiCalculator } from '@/components/landing/RoiCalculator';
import { VipPunctualityCard } from '@/components/landing/VipPunctualityCard';
import { WatilloLogo } from '@/components/watillo-logo';

export default function LandingPage() {
  const [awarenessId, setAwarenessId] = useState<'none' | 'paper' | 'terminal'>('none');
  const [sectorId, setSectorId] = useState<string>(SECTOR_TRANSFORMATIONS[0].id);
  const [openFaq, setOpenFaq] = useState<number | null>(0);

  const activeAwareness =
    AWARENESS_SCENARIOS.find((s) => s.id === awarenessId) ?? AWARENESS_SCENARIOS[0];
  const activeSector =
    SECTOR_TRANSFORMATIONS.find((s) => s.id === sectorId) ?? SECTOR_TRANSFORMATIONS[0];

  return (
    <div className="min-h-screen overflow-x-clip bg-[#F4F7FD] text-slate-900 font-sans antialiased selection:bg-[#1D4ED8] selection:text-white pb-20 sm:pb-0">
      {/* ==================== 0. BANDEAU D'ANNONCE OFFICIEL ==================== */}
      <aside
        aria-label="Offre Watillo Enterprise"
        className="bg-gradient-to-r from-[#0B1224] via-[#10265E] to-[#1D4ED8] text-white text-[11px] sm:text-xs font-bold py-2 px-3 sm:px-4 text-center border-b border-blue-400/20 relative z-50"
      >
        <div className="max-w-7xl mx-auto flex items-center justify-center gap-2 sm:gap-2.5 flex-wrap">
          <span className="inline-block px-2 sm:px-2.5 py-0.5 rounded-full bg-emerald-400 text-slate-950 text-[10px] font-black uppercase tracking-wider">
            Essai 14 jours offert
          </span>
          <span className="hidden sm:inline text-blue-100">
            Zéro boîtier à acheter • Dès 5 000 FCFA/mois • Toutes fonctionnalités incluses dans chaque formule •
          </span>
          <span className="sm:hidden text-blue-100">Dès 5 000 F/mois • Zéro matériel •</span>
          <Link
            href="/register"
            className="underline font-black text-emerald-300 hover:text-white inline-flex items-center gap-1"
          >
            Créer mon compte &rarr;
          </Link>
        </div>
      </aside>

      {/* ==================== 1. HEADER NAVIGATION ÉPURÉ ==================== */}
      <header className="sticky top-0 z-40 backdrop-blur-xl bg-white/95 border-b border-slate-200/80 shadow-xs">
        <div className="max-w-7xl mx-auto px-3 sm:px-6 lg:px-8 h-16 sm:h-20 flex items-center justify-between gap-2 sm:gap-4">
          <Link href="/" className="flex items-center gap-2 sm:gap-3 group shrink-0">
            <div className="w-8 h-8 sm:w-10 sm:h-10 rounded-xl sm:rounded-2xl bg-gradient-to-br from-[#0B1224] to-[#1D4ED8] flex items-center justify-center shadow-sm group-hover:scale-105 transition">
              <WatilloLogo className="w-5 h-5 sm:w-6 sm:h-6" color="#FFFFFF" accentColor="#10B981" />
            </div>
            <span className="font-black text-base sm:text-xl text-slate-900 tracking-tight flex items-center gap-1.5 sm:gap-2 whitespace-nowrap">
              Watillo
              <span className="text-[9px] sm:text-[11px] font-extrabold px-1.5 sm:px-2.5 py-0.5 rounded-full bg-blue-50 text-[#1D4ED8] border border-blue-200">
                Enterprise
              </span>
            </span>
          </Link>

          <nav
            aria-label="Navigation principale"
            className="hidden xl:flex items-center gap-6 text-xs font-bold text-slate-600 whitespace-nowrap"
          >
            <a href="#pourquoi" className="hover:text-[#1D4ED8] transition">
              Pourquoi suivre ?
            </a>
            <a href="#demo" className="hover:text-[#1D4ED8] transition">
              Aperçu Live
            </a>
            <a href="#metiers" className="hover:text-[#1D4ED8] transition">
              Secteurs
            </a>
            <a href="#avis" className="hover:text-[#1D4ED8] transition">
              Témoignages
            </a>
            <a href="#tarifs" className="hover:text-[#1D4ED8] transition">
              Tarifs
            </a>
            <a href="#faq" className="hover:text-[#1D4ED8] transition">
              FAQ
            </a>
          </nav>

          <div className="flex items-center gap-1.5 sm:gap-2.5 shrink-0">
            <Link
              href="/apk"
              className="hidden md:inline-flex items-center gap-1.5 px-3 py-2 rounded-xl border border-emerald-200 bg-emerald-50 hover:bg-emerald-100 text-xs font-extrabold text-emerald-800 transition whitespace-nowrap"
            >
              <Download className="w-3.5 h-3.5" />
              <span>Apps APK</span>
            </Link>

            <Link
              href="/login"
              className="px-2.5 sm:px-3.5 py-2 rounded-xl border border-slate-200 bg-white hover:bg-slate-50 text-[11px] sm:text-xs font-extrabold text-slate-700 transition whitespace-nowrap"
            >
              Connexion
            </Link>

            <Link
              href="/register"
              className="inline-flex items-center gap-1 sm:gap-1.5 px-3 sm:px-5 py-2 sm:py-2.5 rounded-xl bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] hover:from-blue-700 hover:to-blue-600 text-[11px] sm:text-xs font-extrabold text-white shadow-lg shadow-blue-600/20 transition active:scale-95 whitespace-nowrap"
            >
              <span className="sm:hidden">Essai</span>
              <span className="hidden sm:inline">Essai 14 Jours</span>
              <ArrowRight className="w-3.5 h-3.5" />
            </Link>
          </div>
        </div>
      </header>

      {/* ==================== 2. HERO ÉDITORIAL & MOTION SHOWCASE ==================== */}
      <section className="relative overflow-hidden bg-gradient-to-b from-[#F4F7FD] via-white to-[#FFFFFF] pt-12 pb-16 sm:pt-16 sm:pb-24">
        <div className="pointer-events-none absolute -top-24 -right-24 w-[460px] h-[460px] rounded-full bg-blue-100/70 blur-3xl" />
        <div className="pointer-events-none absolute top-40 -left-24 w-[380px] h-[380px] rounded-full bg-emerald-100/50 blur-3xl" />

        <div className="relative max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 grid grid-cols-1 lg:grid-cols-12 gap-12 lg:gap-10 items-center">
          {/* Colonne gauche : Message exécutif humain */}
          <div className="lg:col-span-6 space-y-6 animate-reveal-up">
            <div className="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-[#0B1224] text-white text-xs font-bold tracking-wide shadow-sm">
              <span className="w-2 h-2 rounded-full bg-emerald-400" />
              Pilotage d’équipe sur mobile • Pour Dirigeants &amp; DRH
            </div>

            <h1 className="text-3xl sm:text-5xl lg:text-[52px] font-black text-slate-900 tracking-tight leading-[1.08]">
              Chaque retard non mesuré vous coûte deux fois :{' '}
              <span className="text-[#1D4ED8]">en salaire versé, et en motivation des meilleurs.</span>
            </h1>

            <p className="text-base sm:text-lg text-slate-600 leading-relaxed max-w-xl">
              Watillo transforme le téléphone de chaque collaborateur en pointeuse fiable sur place. Même à 100 km de vos bureaux, vous voyez en direct qui est au poste — et vous récompensez vos meilleurs éléments avec leur{' '}
              <strong className="text-slate-900">Carte de Ponctualité VIP</strong>.
            </p>

            {/* Sticker exécutif : Standard des groupes structurés */}
            <div className="inline-flex items-start sm:items-center gap-3 px-4 py-3 rounded-2xl bg-white/95 border border-blue-200/80 shadow-sm shadow-blue-950/5 max-w-xl">
              <div className="w-8 h-8 rounded-xl bg-gradient-to-br from-[#0B1224] to-[#1D4ED8] flex items-center justify-center shrink-0 mt-0.5 sm:mt-0">
                <Award className="w-4 h-4 text-amber-300" />
              </div>
              <div className="text-xs leading-snug text-slate-700">
                <span className="font-black text-slate-900">
                  Hissez votre entreprise aux standards des groupes structurés :
                </span>{' '}
                une discipline moderne qui booste votre performance et que vos clients et partenaires remarquent immédiatement.
              </div>
            </div>

            <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-3.5 pt-2">
              <Link
                href="/register"
                className="inline-flex items-center justify-center gap-2.5 px-7 py-4 rounded-2xl bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] hover:from-blue-700 hover:to-blue-600 text-white font-black text-sm shadow-xl shadow-blue-600/25 transition active:scale-95"
              >
                <span>Démarrer mon essai gratuit (14 jours)</span>
                <ArrowRight className="w-4 h-4" />
              </Link>

              <a
                href="#demo"
                className="inline-flex items-center justify-center gap-2 px-6 py-4 rounded-2xl bg-white hover:bg-slate-50 border border-slate-200 text-slate-800 font-extrabold text-sm shadow-xs transition"
              >
                <span>Voir les Cartes VIP &amp; l’aperçu</span>
              </a>
            </div>

            <div className="pt-2 flex flex-wrap items-center gap-x-6 gap-y-2 text-xs font-semibold text-slate-600">
              <span className="flex items-center gap-1.5">
                <CheckCircle2 className="w-4 h-4 text-emerald-600" />
                Sans carte bancaire
              </span>
              <span className="flex items-center gap-1.5">
                <CheckCircle2 className="w-4 h-4 text-emerald-600" />
                Zéro boîtier à acheter
              </span>
              <span className="flex items-center gap-1.5">
                <CheckCircle2 className="w-4 h-4 text-emerald-600" />
                Dès 5 000 F/mois (plafonné à 15 000 F)
              </span>
            </div>
          </div>

          {/* Colonne droite : Composition Motion Design Produit + Carte VIP EMV */}
          <div className="lg:col-span-6 relative flex flex-col items-center">
            <div className="w-full max-w-md space-y-4 animate-float-slow">
              {/* Carte de statut dirigeant live */}
              <div className="rounded-2xl bg-white/95 backdrop-blur-md border border-slate-200/90 shadow-lg px-4 py-3 flex items-center justify-between">
                <div className="flex items-center gap-2.5">
                  <span className="w-2.5 h-2.5 rounded-full bg-emerald-500 animate-pulse" />
                  <div>
                    <p className="text-xs font-black text-slate-900">Ouverture Siège • 07:54</p>
                    <p className="text-[11px] text-slate-500 font-medium">
                      18 / 18 collaborateurs pointés sur place
                    </p>
                  </div>
                </div>
                <span className="text-[11px] font-extrabold px-2.5 py-1 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200">
                  100 % à l’heure
                </span>
              </div>

              {/* Véritable Carte VIP Black Edition de l'application */}
              <div className="rounded-[28px] p-2 bg-gradient-to-br from-[#0B1224] via-[#132042] to-[#1E3A8A] shadow-2xl shadow-blue-950/30 border border-blue-400/20">
                <VipPunctualityCard presetKey="Irréprochable" interactiveBareme={false} />
              </div>

              {/* Tuiles d'assurance infalsifiables sous la carte */}
              <div className="grid grid-cols-2 gap-3">
                <div className="rounded-2xl bg-white border border-slate-200/90 shadow-md px-4 py-3 flex items-center gap-3">
                  <div className="w-9 h-9 rounded-xl bg-blue-50 border border-blue-200 flex items-center justify-center shrink-0">
                    <Wifi className="w-4 h-4 text-[#1D4ED8]" />
                  </div>
                  <div className="min-w-0">
                    <p className="text-xs font-black text-slate-900 truncate">GPS + Wi-Fi Bâtiment</p>
                    <p className="text-[10px] text-slate-500 truncate">Passe sous dalle béton</p>
                  </div>
                </div>

                <div className="rounded-2xl bg-white border border-slate-200/90 shadow-md px-4 py-3 flex items-center gap-3">
                  <div className="w-9 h-9 rounded-xl bg-emerald-50 border border-emerald-200 flex items-center justify-center shrink-0">
                    <Lock className="w-4 h-4 text-emerald-600" />
                  </div>
                  <div className="min-w-0">
                    <p className="text-xs font-black text-slate-900 truncate">1 Visage = 1 Compte</p>
                    <p className="text-[10px] text-slate-500 truncate">Zéro triche entre amis</p>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* ==================== 3. BANDEAU CHIFFRES CLÉS ÉPURÉ ==================== */}
      <section className="bg-white border-y border-slate-200/80 py-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 grid grid-cols-2 lg:grid-cols-4 gap-8 lg:gap-0 lg:divide-x divide-slate-200 text-center">
          <div className="px-4 space-y-1">
            <p className="text-3xl sm:text-4xl font-black text-[#1D4ED8] tracking-tight">0,8 s</p>
            <p className="text-xs sm:text-sm font-bold text-slate-800">Temps de pointage sur site</p>
            <p className="text-[11px] text-slate-500">Sans file d’attente le matin</p>
          </div>
          <div className="px-4 space-y-1">
            <p className="text-3xl sm:text-4xl font-black text-slate-900 tracking-tight">0 FCFA</p>
            <p className="text-xs sm:text-sm font-bold text-slate-800">Matériel ou câblage à payer</p>
            <p className="text-[11px] text-slate-500">Les smartphones déjà en poche suffisent</p>
          </div>
          <div className="px-4 space-y-1">
            <p className="text-3xl sm:text-4xl font-black text-emerald-600 tracking-tight">100 %</p>
            <p className="text-xs sm:text-sm font-bold text-slate-800">Actif hors réseau &amp; coupure</p>
            <p className="text-[11px] text-slate-500">Horodatage satellite infalsifiable</p>
          </div>
          <div className="px-4 space-y-1">
            <p className="text-3xl sm:text-4xl font-black text-slate-900 tracking-tight">15 min</p>
            <p className="text-xs sm:text-sm font-bold text-slate-800">Pour éditer toute la paie</p>
            <p className="text-[11px] text-slate-500">Export Excel &amp; PDF certifié en 1 clic</p>
          </div>
        </div>
      </section>

      {/* ==================== 4. PRISE DE CONSCIENCE & 6 LEVIERS DIRIGEANT (AÉRÉ) ==================== */}
      <section id="pourquoi" className="py-24 sm:py-28 bg-white">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 grid grid-cols-1 lg:grid-cols-12 gap-12 lg:gap-16 items-start">
          {/* Colonne gauche sticky : Diagnostic interactif de votre situation actuelle */}
          <div className="lg:col-span-5 lg:sticky lg:top-28 space-y-6">
            <div className="space-y-3">
              <span className="text-xs font-extrabold uppercase tracking-widest text-[#1D4ED8]">
                Ce que vous ne voyez pas encore
              </span>
              <h2 className="text-3xl sm:text-4xl font-black text-slate-900 tracking-tight leading-tight">
                Même sans cahier ni badgeuse, l’absence de suivi vous coûte déjà cher.
              </h2>
              <p className="text-sm sm:text-base text-slate-600 leading-relaxed">
                Sélectionnez comment vous gérez les arrivées aujourd’hui pour voir l’angle mort qui pèse sur votre entreprise :
              </p>
            </div>

            {/* Switcher 3 situations réelles (remplace les murs de cartes rouges) */}
            <div className="rounded-3xl bg-[#F4F7FD] border border-blue-200/70 p-6 space-y-5">
              <div className="flex flex-wrap gap-2">
                {AWARENESS_SCENARIOS.map((sc) => {
                  const selected = sc.id === awarenessId;
                  return (
                    <button
                      key={sc.id}
                      type="button"
                      onClick={() => setAwarenessId(sc.id)}
                      className={`px-3 py-2 rounded-xl text-xs font-extrabold transition cursor-pointer border ${
                        selected
                          ? 'bg-[#0B1224] text-white border-[#0B1224] shadow-sm'
                          : 'bg-white text-slate-700 border-slate-200 hover:border-blue-300'
                      }`}
                    >
                      {sc.tabLabel}
                    </button>
                  );
                })}
              </div>

              <div key={activeAwareness.id} className="animate-reveal-up space-y-4">
                <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-rose-50 border border-rose-200 text-[11px] font-black text-rose-700">
                  Impact invisible : {activeAwareness.hiddenLeak}
                </div>

                <h3 className="text-lg font-black text-slate-900 leading-snug">
                  {activeAwareness.headline}
                </h3>

                <p className="text-xs sm:text-sm text-slate-600 leading-relaxed">
                  {activeAwareness.description}
                </p>

                <div className="pt-3 border-t border-blue-200/60 space-y-2">
                  {activeAwareness.realityMetrics.map((m, i) => (
                    <div key={i} className="flex items-center justify-between text-xs">
                      <span className="text-slate-600 font-medium">{m.label}</span>
                      <span className="font-extrabold text-slate-900">{m.value}</span>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          </div>

          {/* Colonne droite : Liste éditoriale numérotée 01 -> 06 (zéro mur de boîtes) */}
          <div className="lg:col-span-7 space-y-4">
            <div className="pb-4 border-b border-slate-200">
              <span className="text-xs font-extrabold uppercase tracking-widest text-emerald-700">
                Pourquoi les dirigeants adoptent Watillo
              </span>
              <h3 className="text-2xl sm:text-3xl font-black text-slate-900 tracking-tight mt-1">
                6 bénéfices concrets dès la première semaine
              </h3>
            </div>

            <div className="divide-y divide-slate-200/80">
              {WHY_TRACK_POINTS.map((point) => (
                <div
                  key={point.number}
                  className="py-6 sm:py-7 flex flex-col sm:flex-row gap-4 sm:gap-7 group hover:bg-[#F8FAFF] -mx-4 px-4 rounded-2xl transition"
                >
                  <div className="shrink-0 flex items-center sm:items-start gap-3">
                    <span className="text-2xl sm:text-3xl font-black font-mono text-slate-300 group-hover:text-[#1D4ED8] transition">
                      {point.number}
                    </span>
                  </div>

                  <div className="space-y-2">
                    <span className="inline-block text-[10px] font-extrabold uppercase tracking-wider px-2.5 py-0.5 rounded-full bg-blue-50 text-[#1D4ED8] border border-blue-200">
                      {point.badge}
                    </span>
                    <h4 className="text-lg sm:text-xl font-black text-slate-900 leading-snug">
                      {point.title}
                    </h4>
                    <p className="text-sm text-slate-600 leading-relaxed">{point.description}</p>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* ==================== 5. SHOWCASE SOMBRE INTERACTIF + VRAIE CARTE VIP ==================== */}
      <DemoShowcase />

      {/* ==================== 6. TRANSFORMATIONS PAR SECTEUR (SWITCHER ÉPURÉ) ==================== */}
      <section id="metiers" className="py-24 sm:py-28 bg-white">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 lg:px-8 space-y-10">
          <div className="max-w-3xl mx-auto text-center space-y-3">
            <span className="text-xs font-extrabold uppercase tracking-widest text-[#1D4ED8]">
              Adapté à votre réalité terrain
            </span>
            <h2 className="text-3xl sm:text-5xl font-black text-slate-900 tracking-tight">
              Un même système, quatre terrains exigeants.
            </h2>
            <p className="text-sm sm:text-base text-slate-600">
              Choisissez votre domaine d’activité pour voir comment la première semaine change concrètement pour la direction :
            </p>
          </div>

          {/* Sélecteur de secteur en pilules */}
          <div className="flex flex-wrap justify-center gap-2.5">
            {SECTOR_TRANSFORMATIONS.map((sec) => {
              const selected = sec.id === sectorId;
              return (
                <button
                  key={sec.id}
                  type="button"
                  onClick={() => setSectorId(sec.id)}
                  className={`px-4 py-2.5 rounded-xl text-xs sm:text-sm font-extrabold transition cursor-pointer border ${
                    selected
                      ? 'bg-[#0B1224] text-white border-[#0B1224] shadow-lg shadow-slate-900/15'
                      : 'bg-[#F4F7FD] text-slate-700 border-slate-200 hover:border-blue-300 hover:bg-blue-50/40'
                  }`}
                >
                  {sec.tabLabel}
                </button>
              );
            })}
          </div>

          {/* Un seul panneau focalisé Avant / Après avec animation de transition */}
          <div
            key={activeSector.id}
            className="animate-reveal-up rounded-3xl bg-[#F4F7FD] border border-blue-200/80 p-7 sm:p-10 shadow-xl shadow-blue-950/5 space-y-8"
          >
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-blue-200/70 pb-6">
              <div className="space-y-1">
                <div className="inline-flex items-center gap-2 text-xs font-extrabold text-[#1D4ED8] uppercase tracking-wider">
                  <Building2 className="w-4 h-4" />
                  {activeSector.sector}
                </div>
                <h3 className="text-xl sm:text-2xl font-black text-slate-900">
                  {activeSector.headline}
                </h3>
              </div>
              <span className="self-start md:self-center px-3.5 py-1.5 rounded-full bg-white border border-blue-200 text-xs font-bold text-slate-700 whitespace-nowrap">
                {activeSector.size}
              </span>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
              <div className="p-6 rounded-2xl bg-white border border-rose-200/80 space-y-2.5">
                <span className="inline-block text-[11px] font-black uppercase tracking-wider text-rose-700 bg-rose-50 px-2.5 py-0.5 rounded-full">
                  Avant Watillo
                </span>
                <p className="text-sm text-slate-700 leading-relaxed">{activeSector.before}</p>
              </div>

              <div className="p-6 rounded-2xl bg-white border border-emerald-200/80 space-y-2.5">
                <span className="inline-block text-[11px] font-black uppercase tracking-wider text-emerald-700 bg-emerald-50 px-2.5 py-0.5 rounded-full">
                  Avec Watillo Enterprise
                </span>
                <p className="text-sm text-slate-700 leading-relaxed">{activeSector.after}</p>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-4 pt-2">
              {activeSector.metrics.map((m, idx) => (
                <div
                  key={idx}
                  className="p-4 rounded-2xl bg-white border border-slate-200/80 flex items-center justify-between sm:block text-left sm:text-center"
                >
                  <span className="text-xs font-semibold text-slate-500">{m.label}</span>
                  <p className="text-base sm:text-lg font-black text-[#1D4ED8] sm:mt-1">{m.value}</p>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* ==================== 7. COMPARATIF SANS DÉTOUR ==================== */}
      <section id="comparatif" className="py-24 bg-[#F4F7FD]">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 space-y-10">
          <div className="max-w-3xl mx-auto text-center space-y-3">
            <span className="text-xs font-extrabold uppercase tracking-widest text-[#1D4ED8]">
              Comparaison objective
            </span>
            <h2 className="text-3xl sm:text-4xl font-black text-slate-900 tracking-tight">
              Pourquoi abandonner le cahier — et éviter la badgeuse murale
            </h2>
          </div>

          <div className="overflow-x-auto rounded-3xl border border-slate-200 bg-white shadow-lg shadow-blue-950/5">
            <table className="w-full text-left border-collapse min-w-[760px]">
              <thead>
                <tr className="border-b border-slate-200 bg-slate-50/80 text-xs font-extrabold uppercase tracking-wider text-slate-600">
                  <th className="p-5">Critère de décision</th>
                  <th className="p-5 text-slate-500">Aucun outil</th>
                  <th className="p-5 text-slate-500">Cahier / Excel</th>
                  <th className="p-5 text-rose-700">Boîtier mural</th>
                  <th className="p-5 bg-[#0B1224] text-white">Watillo Enterprise</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 text-xs sm:text-sm">
                {COMPARISON_ROWS.map((row, idx) => (
                  <tr key={idx} className="hover:bg-blue-50/20 transition">
                    <td className="p-5 font-bold text-slate-900">{row.criterion}</td>
                    <td className="p-5 text-slate-500">{row.none}</td>
                    <td className="p-5 text-slate-600">{row.paper}</td>
                    <td className="p-5 text-rose-700 font-medium">{row.terminal}</td>
                    <td className="p-5 bg-blue-50/70 font-extrabold text-[#1D4ED8]">
                      <span className="inline-flex items-center gap-2">
                        <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
                        {row.watillo}
                      </span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </section>

      {/* ==================== 8. AVIS CLIENTS RÉALISTES (PREUVE SOCIALE) ==================== */}
      <section id="avis" className="py-24 sm:py-28 bg-white">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 space-y-12">
          <div className="max-w-3xl mx-auto text-center space-y-3">
            <span className="text-xs font-extrabold uppercase tracking-widest text-emerald-700">
              Retours du terrain
            </span>
            <h2 className="text-3xl sm:text-5xl font-black text-slate-900 tracking-tight">
              Ils ont mis fin aux discussions tendues de fin de mois.
            </h2>
            <p className="text-sm sm:text-base text-slate-600">
              Des dirigeants de PME, de chantiers et d’établissements de santé racontent ce qui a changé dès les deux premières semaines :
            </p>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-3 gap-7">
            {CLIENT_REVIEWS.map((review) => (
              <article
                key={review.id}
                className="p-7 rounded-3xl bg-[#F4F7FD] border border-blue-100 flex flex-col justify-between gap-6 hover:-translate-y-1 hover:shadow-lg transition duration-300"
              >
                <div className="space-y-4">
                  <div className="flex items-center justify-between">
                    <Quote className="w-6 h-6 text-[#1D4ED8]/40" />
                    <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-emerald-50 border border-emerald-200 text-[11px] font-black text-emerald-800">
                      <TrendingUp className="w-3.5 h-3.5" />
                      {review.impactMetric}
                    </span>
                  </div>

                  <p className="text-sm text-slate-700 leading-relaxed">
                    « {review.quote} »
                  </p>
                </div>

                <div className="pt-5 border-t border-blue-200/60 flex items-center gap-3.5">
                  <div className="w-11 h-11 rounded-2xl bg-gradient-to-br from-[#0B1224] to-[#1D4ED8] text-white font-black text-sm flex items-center justify-center shrink-0">
                    {review.initials}
                  </div>
                  <div className="min-w-0">
                    <p className="text-sm font-black text-slate-900 truncate">{review.name}</p>
                    <p className="text-xs font-bold text-[#1D4ED8] truncate">
                      {review.role} • {review.company}
                    </p>
                    <p className="text-[11px] text-slate-500 truncate">
                      {review.city} • {review.teamSize}
                    </p>
                  </div>
                </div>
              </article>
            ))}
          </div>
        </div>
      </section>

      {/* ==================== 9. SIMULATEUR ROI INTERACTIF ==================== */}
      <RoiCalculator />

      {/* ==================== 10. TARIFS TRANSPARENTS (100 % FONCTIONNALITÉS IDENTIQUES) ==================== */}
      <section id="tarifs" className="py-24 sm:py-28 bg-white">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 space-y-12">
          <div className="max-w-3xl mx-auto text-center space-y-3">
            <span className="text-xs font-extrabold uppercase tracking-widest text-[#1D4ED8]">
              Tarification transparente • Sans surprise
            </span>
            <h2 className="text-3xl sm:text-5xl font-black text-slate-900 tracking-tight">
              Toutes les fonctionnalités dès 5 000 FCFA/mois.
            </h2>
            <p className="text-sm sm:text-base text-slate-600">
              Même sécurité, même reconnaissance faciale et mêmes Cartes VIP sur les 3 formules :{' '}
              <strong className="text-slate-900">seul votre effectif actif détermine votre palier</strong>.
            </p>
          </div>

          {/* Bloc compact des fonctionnalités partagées à 100 % */}
          <div className="max-w-5xl mx-auto rounded-3xl bg-[#F4F7FD] border border-blue-200/80 p-6 sm:p-8 space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 border-b border-blue-200/60 pb-3">
              <div className="flex items-center gap-2">
                <Award className="w-5 h-5 text-[#1D4ED8]" />
                <span className="text-sm font-black text-slate-900">
                  Inclus dans 100 % des abonnements (Starter, Croissance &amp; Illimité)
                </span>
              </div>
              <span className="text-xs font-extrabold text-emerald-700">
                Aucune option verrouillée
              </span>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-x-8 gap-y-2.5">
              {SHARED_PLATFORM_FEATURES.map((feat, idx) => (
                <div key={idx} className="flex items-start gap-2.5 text-xs sm:text-sm text-slate-700">
                  <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0 mt-0.5" />
                  <span>{feat}</span>
                </div>
              ))}
            </div>
          </div>

          {/* Grille des 3 packs */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-7 items-stretch">
            {PRICING_PLANS.map((plan) => (
              <div
                key={plan.id}
                className={`p-8 rounded-3xl flex flex-col justify-between gap-6 transition ${
                  plan.highlighted
                    ? 'bg-gradient-to-b from-[#0B1224] to-[#13224A] text-white shadow-2xl shadow-blue-950/25 border-2 border-blue-400/50 relative'
                    : 'bg-[#F4F7FD] border border-slate-200 text-slate-900'
                }`}
              >
                <div className="space-y-4">
                  <div className="flex items-center justify-between gap-2">
                    <span
                      className={`text-xs font-extrabold uppercase tracking-wider ${
                        plan.highlighted ? 'text-blue-200' : 'text-[#1D4ED8]'
                      }`}
                    >
                      {plan.range}
                    </span>
                    {plan.badge && (
                      <span
                        className={`text-[10px] font-black px-2.5 py-1 rounded-full ${
                          plan.highlighted
                            ? 'bg-emerald-400 text-slate-950'
                            : 'bg-white text-slate-700 border border-slate-200'
                        }`}
                      >
                        {plan.badge}
                      </span>
                    )}
                  </div>

                  <div>
                    <h3 className="text-2xl font-black">{plan.name}</h3>
                    <p
                      className={`text-xs mt-1.5 leading-relaxed ${
                        plan.highlighted ? 'text-slate-300' : 'text-slate-600'
                      }`}
                    >
                      {plan.subtitle}
                    </p>
                  </div>

                  <div
                    className={`py-4 border-y ${
                      plan.highlighted ? 'border-white/15' : 'border-slate-200'
                    }`}
                  >
                    <div className="flex items-baseline gap-1.5">
                      <span className="text-4xl font-black tracking-tight">{plan.price}</span>
                      <span
                        className={`text-xs font-bold ${
                          plan.highlighted ? 'text-slate-300' : 'text-slate-500'
                        }`}
                      >
                        FCFA / mois
                      </span>
                    </div>
                    <p
                      className={`text-[11px] font-semibold mt-1.5 ${
                        plan.highlighted ? 'text-emerald-300' : 'text-emerald-700'
                      }`}
                    >
                      {plan.unitNote}
                    </p>
                  </div>

                  <div
                    className={`space-y-2 text-xs ${
                      plan.highlighted ? 'text-blue-100' : 'text-slate-700'
                    }`}
                  >
                    <p className="flex items-center gap-2 font-bold">
                      <Check className="w-4 h-4 text-emerald-500 shrink-0" />
                      100 % des fonctionnalités ci-dessus incluses
                    </p>
                    <p className="flex items-center gap-2 font-bold">
                      <Check className="w-4 h-4 text-emerald-500 shrink-0" />
                      Essai gratuit complet de 14 jours sans carte
                    </p>
                  </div>
                </div>

                <Link
                  href={`/register?plan=${plan.id}`}
                  className={`w-full py-3.5 px-5 rounded-2xl font-black text-xs sm:text-sm flex items-center justify-center gap-2 transition active:scale-95 ${
                    plan.highlighted
                      ? 'bg-white text-[#0B1224] hover:bg-blue-50 shadow-lg'
                      : 'bg-[#1D4ED8] hover:bg-blue-700 text-white shadow-md shadow-blue-600/20'
                  }`}
                >
                  <span>{plan.ctaLabel}</span>
                  <ArrowRight className="w-4 h-4" />
                </Link>
              </div>
            ))}
          </div>

          {/* Garantie Zéro Risque */}
          <div className="max-w-4xl mx-auto p-6 rounded-2xl bg-emerald-50 border border-emerald-200 flex flex-col sm:flex-row items-center gap-4 text-center sm:text-left">
            <div className="w-12 h-12 rounded-2xl bg-white border border-emerald-200 flex items-center justify-center shrink-0">
              <ShieldCheck className="w-6 h-6 text-emerald-600" />
            </div>
            <div>
              <h4 className="text-sm font-black text-emerald-950">
                Garantie Essai Réel 14 Jours — Zéro engagement caché
              </h4>
              <p className="text-xs text-emerald-900 mt-1 leading-relaxed">
                Testez Watillo avec votre vraie équipe pendant deux semaines complètes. Si vous ne constatez pas une amélioration immédiate de la ponctualité et de la sérénité paie, vous ne payez rien.
              </p>
            </div>
          </div>
        </div>
      </section>

      {/* ==================== 11. FAQ ACCORDÉON ==================== */}
      <section id="faq" className="py-24 bg-[#F4F7FD]">
        <div className="max-w-4xl mx-auto px-4 sm:px-6 lg:px-8 space-y-10">
          <div className="text-center space-y-3">
            <span className="text-xs font-extrabold uppercase tracking-widest text-[#1D4ED8]">
              Questions fréquentes
            </span>
            <h2 className="text-3xl sm:text-4xl font-black text-slate-900 tracking-tight">
              Tout ce que les dirigeants vérifient avant de démarrer
            </h2>
          </div>

          <div className="space-y-3">
            {FAQS.map((item, idx) => {
              const isOpen = openFaq === idx;
              return (
                <div
                  key={idx}
                  className="rounded-2xl bg-white border border-slate-200/90 overflow-hidden shadow-xs"
                >
                  <button
                    type="button"
                    onClick={() => setOpenFaq(isOpen ? null : idx)}
                    className="w-full px-6 py-5 flex items-center justify-between gap-4 text-left cursor-pointer hover:bg-slate-50/70 transition"
                  >
                    <span className="text-sm sm:text-base font-black text-slate-900">
                      {item.question}
                    </span>
                    <ChevronDown
                      className={`w-5 h-5 text-slate-500 shrink-0 transition-transform duration-200 ${
                        isOpen ? 'rotate-180 text-[#1D4ED8]' : ''
                      }`}
                    />
                  </button>
                  {isOpen && (
                    <div className="px-6 pb-5 pt-0 text-xs sm:text-sm text-slate-600 leading-relaxed border-t border-slate-100">
                      <p className="pt-4">{item.answer}</p>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* ==================== 12. CLOSING CONVERSION BANNER (SANS ÉTOILE IA) ==================== */}
      <section className="py-24 bg-[#0B1224] text-white relative overflow-hidden">
        <div className="pointer-events-none absolute -top-24 right-1/4 w-96 h-96 bg-blue-600/20 rounded-full blur-3xl" />

        <div className="relative max-w-4xl mx-auto px-4 sm:px-6 lg:px-8 text-center space-y-7">
          <div className="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-white/10 border border-white/15 text-xs font-extrabold uppercase tracking-wider text-emerald-300">
            <Clock className="w-3.5 h-3.5" />
            Prêt dès demain matin à 08h00
          </div>

          <h2 className="text-3xl sm:text-5xl font-black tracking-tight leading-tight">
            Donnez à votre entreprise la discipline des meilleurs groupes — en 3 minutes.
          </h2>

          <p className="text-sm sm:text-base text-slate-300 max-w-2xl mx-auto leading-relaxed">
            Ouvrez votre espace entreprise isolé, choisissez la taille de votre équipe (à partir de 1 salarié) et observez la différence dès la première prise de poste.
          </p>

          <div className="flex flex-col sm:flex-row items-center justify-center gap-4 pt-2">
            <Link
              href="/register"
              className="w-full sm:w-auto inline-flex items-center justify-center gap-2.5 px-8 py-4 rounded-2xl bg-gradient-to-r from-[#2563EB] to-[#1D4ED8] hover:from-blue-600 hover:to-blue-700 text-white font-black text-sm shadow-xl shadow-blue-600/30 transition active:scale-95"
            >
              <span>Créer mon compte Entreprise gratuit</span>
              <ArrowRight className="w-4 h-4" />
            </Link>

            <Link
              href="/login"
              className="w-full sm:w-auto inline-flex items-center justify-center gap-2 px-7 py-4 rounded-2xl bg-white/10 hover:bg-white/15 border border-white/15 text-white font-extrabold text-sm transition"
            >
              <span>Déjà client ? Se connecter</span>
            </Link>
          </div>
        </div>
      </section>

      {/* ==================== 13. FOOTER OFFICIEL WATILLO ENTERPRISE ==================== */}
      <footer className="border-t border-slate-200 bg-white text-slate-600 text-xs py-12">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 space-y-8">
          <div className="flex flex-col md:flex-row items-center justify-between gap-6 pb-8 border-b border-slate-200">
            <div className="flex items-center gap-3">
              <div className="w-9 h-9 rounded-xl bg-gradient-to-br from-[#0B1224] to-[#1D4ED8] flex items-center justify-center">
                <WatilloLogo className="w-5 h-5" color="#FFFFFF" accentColor="#10B981" />
              </div>
              <div>
                <span className="font-black text-slate-900 text-sm">Watillo Enterprise</span>
                <p className="text-[11px] text-slate-500">
                  Édité par BAROUBA GROUP • Ouagadougou, Burkina Faso
                </p>
              </div>
            </div>

            <div className="flex flex-wrap items-center justify-center gap-5 text-xs font-semibold text-slate-600">
              <Link href="/login" className="hover:text-[#1D4ED8] transition">
                Connexion Dirigeant
              </Link>
              <Link href="/register" className="hover:text-[#1D4ED8] transition">
                Créer un compte
              </Link>
              <a
                href="/apk/watillo-employe.apk"
                download="watillo-employe.apk"
                className="text-emerald-700 font-bold hover:underline"
              >
                APK Watillo Salarié
              </a>
              <a
                href="/apk/watillo-gerant.apk"
                download="watillo-gerant.apk"
                className="text-amber-700 font-bold hover:underline"
              >
                APK Watillo Gérant
              </a>
              <Link href="/apk" className="hover:text-[#1D4ED8] transition">
                Centre APK
              </Link>
              <a href="mailto:contact@baroubagroup.com" className="hover:text-[#1D4ED8] transition">
                contact@baroubagroup.com
              </a>
            </div>
          </div>

          <div className="flex flex-col sm:flex-row items-center justify-between text-[11px] text-slate-500 gap-3">
            <p>© BAROUBA GROUP. Tous droits réservés.</p>
            <p className="font-medium text-slate-500 flex items-center gap-1.5">
              <Smartphone className="w-3.5 h-3.5 text-[#1D4ED8]" />
              Watillo v1.2.4 &amp; Watillo Gérant v1.2.2 • Infrastructure multi-entreprises isolée
            </p>
          </div>
        </div>
      </footer>

      {/* ==================== BARRE STICKY CONVERSION MOBILE ==================== */}
      <div className="sm:hidden fixed bottom-0 inset-x-0 z-50 bg-white/95 backdrop-blur-lg border-t border-slate-200 px-4 py-3 flex items-center justify-between gap-3 shadow-2xl">
        <div className="min-w-0">
          <p className="text-xs font-black text-slate-900 truncate">14 jours gratuits • Sans carte</p>
          <p className="text-[10px] text-[#1D4ED8] font-bold truncate">
            Dès 5 000 F/mois • Zéro matériel
          </p>
        </div>
        <Link
          href="/register"
          className="shrink-0 inline-flex items-center gap-1.5 px-4 py-2.5 rounded-xl bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] text-white font-black text-xs shadow-lg shadow-blue-600/25 active:scale-95"
        >
          <span>Démarrer</span>
          <ArrowRight className="w-3.5 h-3.5" />
        </Link>
      </div>
    </div>
  );
}
