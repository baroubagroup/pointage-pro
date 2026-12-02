'use client';

import React, { Suspense, useState, useEffect } from 'react';
import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { createClient } from '@/lib/supabase/client';
import { WatilloLogo } from '@/components/watillo-logo';
import {
  Download,
  Smartphone,
  ShieldCheck,
  ArrowRight,
  HelpCircle,
  CheckCircle2,
  Briefcase,
  Globe
} from 'lucide-react';

function ApkDownloadContent() {
  const searchParams = useSearchParams();
  const [downloadedApp, setDownloadedApp] = useState<'employe' | 'gerant' | null>(null);
  const [orgName, setOrgName] = useState('Watillo Enterprise');
  const [orgLogo, setOrgLogo] = useState<string | null>(null);

  useEffect(() => {
    if (typeof window !== 'undefined') {
      const localName = localStorage.getItem('pointage_org_name');
      if (localName) setOrgName(localName);
      const localLogo = localStorage.getItem('pointage_org_logo');
      if (localLogo) setOrgLogo(localLogo);
    }
    const fetchOrg = async () => {
      try {
        const supabase = createClient();
        const activeId = typeof window !== 'undefined' ? localStorage.getItem('pointage_org_id') : null;
        let query = supabase.from('pointage_organizations').select('name, security_config');
        query = activeId ? query.eq('id', activeId) : query.order('created_at', { ascending: false });
        const { data } = await query.limit(1).maybeSingle();
        if (data?.name) setOrgName(data.name);
        if (data?.security_config?.org_logo) setOrgLogo(data.security_config.org_logo);
      } catch {}
    };
    fetchOrg();

    const autoTarget = searchParams.get('auto')?.toLowerCase();
    if (autoTarget === 'employe' || autoTarget === 'gerant') {
      const timer = setTimeout(() => {
        triggerDownload(autoTarget);
      }, 450);
      return () => clearTimeout(timer);
    }
  }, [searchParams]);

  const triggerDownload = (target: 'employe' | 'gerant') => {
    setDownloadedApp(target);
    const href = target === 'gerant' ? '/apk/watillo-gerant.apk' : '/apk/watillo-employe.apk';
    const fileName = target === 'gerant' ? 'watillo-gerant.apk' : 'watillo-employe.apk';
    const link = document.createElement('a');
    link.href = href;
    link.setAttribute('download', fileName);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  return (
    <div className="min-h-screen bg-[#F4F7FD] text-slate-800 flex flex-col items-center justify-between p-4 sm:p-6 font-sans">
      {/* En-tête officiel */}
      <header className="w-full max-w-4xl flex items-center justify-between py-4 gap-3">
        <Link href="/" className="flex items-center gap-3 group">
          {orgLogo ? (
            <img
              src={orgLogo}
              alt={orgName}
              className="w-10 h-10 rounded-2xl object-cover shadow-md border border-slate-200 bg-white"
            />
          ) : (
            <div className="w-10 h-10 rounded-2xl bg-[#1D4ED8] flex items-center justify-center font-black text-white shadow-md shadow-blue-500/20">
              <WatilloLogo className="w-6 h-6" color="#FFFFFF" accentColor="#10B981" />
            </div>
          )}
          <div>
            <h1 className="text-base font-extrabold text-slate-900 leading-tight">{orgName}</h1>
            <p className="text-[11px] text-slate-500">Centre Officiel des Applications Android (.APK)</p>
          </div>
        </Link>

        <div className="flex items-center gap-2">
          <Link
            href="/maquette-employe"
            className="hidden sm:inline-flex text-xs bg-white hover:bg-slate-50 text-slate-700 font-bold px-3.5 py-2 rounded-xl border border-slate-200 shadow-xs transition items-center gap-1.5"
          >
            <Globe className="w-3.5 h-3.5 text-emerald-600" />
            <span>Espace Employé Web</span>
          </Link>
          <Link
            href="/login"
            className="text-xs bg-[#1D4ED8] hover:bg-blue-700 text-white font-bold px-3.5 py-2 rounded-xl shadow-sm transition flex items-center gap-1.5"
          >
            <span>Portail Gérant</span>
            <ArrowRight className="w-3.5 h-3.5" />
          </Link>
        </div>
      </header>

      {/* Grille des 2 Applications Natives */}
      <main className="w-full max-w-4xl my-auto py-6 space-y-6">
        <div className="text-center space-y-2 max-w-2xl mx-auto">
          <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-[11px] font-extrabold bg-emerald-50 text-emerald-800 border border-emerald-200">
            <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
            2 Applications Android Natives Compilées • Installation Directe (.APK)
          </span>
          <h2 className="text-2xl sm:text-3xl font-black text-slate-900 tracking-tight">
            Téléchargez les APK officiels Watillo
          </h2>
          <p className="text-xs sm:text-sm text-slate-500 leading-relaxed">
            Chaque profil dispose de son application Android dédiée, 100 % synchronisée en temps réel avec votre espace cloud <strong>{orgName}</strong>.
          </p>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
          {/* CARTE 1 : WATILLO EMPLOYÉ */}
          <div className="bg-white border border-slate-200/90 rounded-3xl p-6 sm:p-7 shadow-xl shadow-slate-200/50 flex flex-col justify-between space-y-5">
            <div className="space-y-4">
              <div className="flex items-center justify-between gap-3">
                <div className="flex items-center gap-3">
                  <img
                    src="/watillo-employe-icon.png"
                    alt="Watillo Employé"
                    className="w-14 h-14 rounded-2xl object-cover border border-slate-200 shadow-sm bg-white"
                  />
                  <div>
                    <span className="text-[10px] font-black uppercase tracking-wider text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-full border border-emerald-200">
                      Pour Collaborateurs
                    </span>
                    <h3 className="text-lg font-black text-slate-900 mt-1">Watillo</h3>
                    <p className="text-[11px] font-mono text-slate-500">v1.2.6 • Build 18 • ~59 Mo</p>
                  </div>
                </div>
              </div>

              <ul className="space-y-2 text-xs text-slate-600">
                <li className="flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
                  <span>Pointage satellite WGS84, Wi-Fi BSSID &amp; exception réouverture 1×/jour</span>
                </li>
                <li className="flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
                  <span>Face ID MLK_GEO_V3 (39 points + vivacité active) obligatoire au pointage</span>
                </li>
                <li className="flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
                  <span>Carte de Ponctualité VIP (Black / Platinum / Émeraude) &amp; classement live</span>
                </li>
                <li className="flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
                  <span>Notifications Push réveil d&apos;écran éteint, rappels &amp; justificatifs 1 clic</span>
                </li>
              </ul>
            </div>

            <div className="space-y-2.5 pt-2">
              <a
                href="/apk/watillo-employe.apk"
                download="watillo-employe.apk"
                onClick={() => setDownloadedApp('employe')}
                className="w-full flex items-center justify-center gap-2.5 bg-emerald-600 hover:bg-emerald-700 active:scale-[0.98] text-white font-extrabold py-3.5 px-5 rounded-2xl shadow-lg shadow-emerald-500/25 transition text-sm"
              >
                <Download className="w-4 h-4" />
                <span>Télécharger Watillo Employé (.APK)</span>
              </a>
              <div className="flex items-center justify-between text-[11px] text-slate-500 px-1">
                <a href="/api/app/download?app=employe" download="watillo-employe.apk" className="text-[#1D4ED8] font-bold hover:underline">
                  Lien API Direct
                </a>
                <Link href="/maquette-employe" className="text-slate-600 font-bold hover:text-slate-900">
                  Ouvrir Espace Employé Web →
                </Link>
              </div>
            </div>
          </div>

          {/* CARTE 2 : WATILLO GÉRANT */}
          <div className="bg-slate-900 border border-blue-500/30 rounded-3xl p-6 sm:p-7 shadow-xl shadow-slate-900/25 text-white flex flex-col justify-between space-y-5">
            <div className="space-y-4">
              <div className="flex items-center justify-between gap-3">
                <div className="flex items-center gap-3">
                  <img
                    src="/watillo-gerant-icon.png"
                    alt="Watillo Gérant"
                    className="w-14 h-14 rounded-2xl object-cover border border-white/15 shadow-sm bg-white"
                  />
                  <div>
                    <span className="text-[10px] font-black uppercase tracking-wider text-amber-300 bg-amber-500/15 px-2 py-0.5 rounded-full border border-amber-400/30">
                      Pour Dirigeants & RH
                    </span>
                    <h3 className="text-lg font-black text-white mt-1">Watillo Gérant</h3>
                    <p className="text-[11px] font-mono text-slate-400">v1.2.4 • Build 7 • ~78 Mo</p>
                  </div>
                </div>
              </div>

              <ul className="space-y-2 text-xs text-slate-300">
                <li className="flex items-center gap-2">
                  <Briefcase className="w-4 h-4 text-amber-400 shrink-0" />
                  <span>Cockpit temps réel WebSocket : présents, retards &amp; raccourci arbitrage</span>
                </li>
                <li className="flex items-center gap-2">
                  <Briefcase className="w-4 h-4 text-amber-400 shrink-0" />
                  <span>Console Classement (verrouillage, Pauses/Départ) &amp; Onglet Sécurité SHA-256</span>
                </li>
                <li className="flex items-center gap-2">
                  <Briefcase className="w-4 h-4 text-amber-400 shrink-0" />
                  <span>Sites, Missions Terrain (Google Maps), Congés validés &amp; Import Excel</span>
                </li>
                <li className="flex items-center gap-2">
                  <Briefcase className="w-4 h-4 text-amber-400 shrink-0" />
                  <span>Alertes Push FCM écran éteint segmentées &amp; exports RH Excel/PDF</span>
                </li>
              </ul>
            </div>

            <div className="space-y-2.5 pt-2">
              <a
                href="/apk/watillo-gerant.apk"
                download="watillo-gerant.apk"
                onClick={() => setDownloadedApp('gerant')}
                className="w-full flex items-center justify-center gap-2.5 bg-gradient-to-r from-amber-500 via-amber-400 to-amber-500 hover:from-amber-400 hover:to-amber-300 active:scale-[0.98] text-slate-950 font-black py-3.5 px-5 rounded-2xl shadow-lg shadow-amber-500/25 transition text-sm"
              >
                <Download className="w-4 h-4" />
                <span>Télécharger Watillo Gérant (.APK)</span>
              </a>
              <div className="flex items-center justify-between text-[11px] text-slate-400 px-1">
                <a href="/api/app/download?app=gerant" download="watillo-gerant.apk" className="text-amber-300 font-bold hover:underline">
                  Lien API Direct
                </a>
                <Link href="/maquette-gerant" className="text-slate-300 font-bold hover:text-white">
                  Ouvrir Espace Gérant Web →
                </Link>
              </div>
            </div>
          </div>
        </div>

        {downloadedApp && (
          <div className="bg-emerald-50 border border-emerald-200 rounded-2xl px-4 py-3 text-xs text-emerald-800 font-bold flex items-center justify-center gap-2 animate-fadeIn">
            <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
            <span>
              Téléchargement de <strong className="font-mono">{downloadedApp === 'gerant' ? 'watillo-gerant.apk' : 'watillo-employe.apk'}</strong> lancé ! Vérifiez vos notifications Android.
            </span>
          </div>
        )}

        {/* Guide d'installation Android */}
        <div className="bg-white rounded-3xl p-5 sm:p-6 border border-slate-200/80 space-y-2.5 shadow-sm">
          <h3 className="text-xs font-bold text-slate-800 flex items-center gap-1.5 uppercase tracking-wide">
            <HelpCircle className="w-4 h-4 text-[#1D4ED8]" />
            Guide d&apos;installation rapide Android (valable pour les 2 APK) :
          </h3>
          <ol className="text-xs text-slate-600 space-y-1.5 list-decimal list-inside pl-1 leading-relaxed">
            <li>Choisissez et téléchargez <strong className="font-mono text-slate-800">watillo-employe.apk</strong> (salariés) ou <strong className="font-mono text-slate-800">watillo-gerant.apk</strong> (dirigeants).</li>
            <li>Ouvrez le fichier depuis la barre de notification ou le dossier <strong className="text-slate-800">Téléchargements</strong>.</li>
            <li>Si Android affiche <em>« Source inconnue »</em>, appuyez sur <strong className="text-slate-800">Paramètres</strong> et cochez <strong className="text-emerald-700">« Autoriser cette source »</strong>.</li>
            <li>Appuyez sur <strong className="text-slate-800">Installer</strong> puis connectez-vous avec votre email professionnel (Gérant) ou QR / jeton d&apos;activation (Collaborateur).</li>
          </ol>
        </div>
      </main>

      <footer className="w-full max-w-4xl text-center py-3 text-xs text-slate-400 flex items-center justify-center gap-2">
        <ShieldCheck className="w-4 h-4 text-emerald-600" />
        <span>Watillo Enterprise • BAROUBA GROUP • Certifié Satellite WGS84 &amp; TLS 1.3</span>
      </footer>
    </div>
  );
}

export default function ApkDownloadPage() {
  return (
    <Suspense fallback={<div className="min-h-screen bg-[#F4F7FD] flex items-center justify-center text-slate-400">Chargement...</div>}>
      <ApkDownloadContent />
    </Suspense>
  );
}
