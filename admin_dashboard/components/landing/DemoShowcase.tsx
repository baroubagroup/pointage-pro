'use client';

import { useState } from 'react';
import {
  BellRing,
  CheckCircle2,
  Clock,
  Download,
  FileSpreadsheet,
  Lock,
  MapPin,
  MessageSquareText,
  Radio,
  ScanFace,
  ShieldAlert,
  ShieldCheck,
  Smartphone,
  Trophy,
  Wifi,
} from 'lucide-react';
import {
  VIP_CARD_PRESETS,
  VipPunctualityCard,
  type VipGradeKey,
} from './VipPunctualityCard';

type DemoTabKey = 'mobile' | 'classement' | 'cockpit' | 'justif' | 'export';

interface DemoTabSpec {
  id: DemoTabKey;
  label: string;
  tag: string;
  title: string;
  summary: string;
  bullets: string[];
}

const DEMO_TABS: DemoTabSpec[] = [
  {
    id: 'mobile',
    label: 'Pointage 0,8s',
    tag: 'Application Salarié • Zéro file d’attente',
    title: 'Votre équipe pointe sur place en un coup d’œil, même hors connexion',
    summary:
      'Dès son arrivée dans le périmètre GPS ou sous le Wi-Fi du bâtiment, le collaborateur valide sa présence par reconnaissance faciale. En coupure électrique ou zone blanche, l’horloge satellite scelle le pointage sur place sans bloquer personne.',
    bullets: [
      'Validation biométrique unique qui bloque tout prêt de téléphone',
      'Fonctionne sous dalle béton (Wi-Fi) et hors réseau (heure satellite)',
      'Dépannage collègue face caméra sur site en cas de panne batterie',
    ],
  },
  {
    id: 'classement',
    label: 'Cartes VIP & Classement',
    tag: 'Motivation positive • Emulation d’équipe',
    title: 'La vraie Carte de Ponctualité VIP que vos meilleurs talents sont fiers d’afficher',
    summary:
      'Plutôt que d’imposer un simple contrôle froid, Watillo transforme l’assiduité en statut officiel. Chaque collaborateur voit son score sur 100, sa progression mensuelle et le barème exact — ce qui crée une saine émulation dès la première semaine.',
    bullets: [
      '4 niveaux visuels réalistes : Black Edition, Platinum Saphir, Émeraude & Alerte',
      'Barème transparent sur 100 pts (cliquez sur « ⓘ » sur la carte pour tester)',
      'Base objective et motivante pour attribuer vos primes d’exemplarité',
    ],
  },
  {
    id: 'cockpit',
    label: 'Cockpit Dirigeant',
    tag: 'Contrôle temps réel • Même en déplacement',
    title: 'Ouvrez votre téléphone à 08h05 : vous savez qui est au poste',
    summary:
      'Plus besoin d’appeler vos chefs d’équipe ou d’attendre le soir. Le tableau de bord Watillo Gérant centralise en direct les arrivées conformes, les retards précis et bloque automatiquement les tentatives de contournement.',
    bullets: [
      'Fil des arrivées en temps réel sur tous vos sites et chantiers',
      'Alerte immédiate en cas de fausse position GPS ou changement de mobile',
      'Neutralisation automatique des absences liées à un congé approuvé',
    ],
  },
  {
    id: 'justif',
    label: 'Retards & Congés',
    tag: 'Arbitrage RH apaisé • Sans lourdeur',
    title: 'Chaque retard est expliqué par écrit, approuvé ou refusé en un clic',
    summary:
      'Quand un imprévu survient (pluie, blocage routier, course urgente), le salarié saisit un court motif écrit sur son mobile. Aucune photo encombrante n’est stockée : vous tranchez sereinement entre excuse validée et retenue justifiée.',
    bullets: [
      'Justificatif textuel clair lié à l’heure réelle d’arrivée',
      'Workflow congés & permissions intégré qui met à jour la paie',
      'Historique infalsifiable qui met fin aux débats de fin de mois',
    ],
  },
  {
    id: 'export',
    label: 'Paie en 1 Clic',
    tag: 'Comptabilité & Audit • Zéro ressaisie',
    title: 'Transformez 2 jours de calculs papier en un export certifié de 15 secondes',
    summary:
      'En fin de mois, vous éditez la synthèse complète par salarié et par chantier : jours présents, retards bruts, retards excusés, absences injustifiées et score VIP pour vos primes.',
    bullets: [
      'Export Excel (.xlsx) prêt pour le logiciel comptable ou le bulletin',
      'Rapport PDF officiel prêt pour archivage et signature',
      'Calcul transparent qui protège l’entreprise comme le salarié',
    ],
  },
];

const VIP_GRADE_OPTIONS: { key: VipGradeKey; shortLabel: string; sub: string }[] = [
  { key: 'Irréprochable', shortLabel: 'Black VIP', sub: '100/100' },
  { key: 'Exemplaire', shortLabel: 'Platinum', sub: '94/100' },
  { key: 'Régulier', shortLabel: 'Émeraude', sub: '82/100' },
  { key: 'Hors cadence', shortLabel: 'Alerte', sub: '61/100' },
];

export function DemoShowcase() {
  const [activeTab, setActiveTab] = useState<DemoTabKey>('classement');
  const [vipGrade, setVipGrade] = useState<VipGradeKey>('Irréprochable');

  const currentSpec = DEMO_TABS.find((t) => t.id === activeTab) ?? DEMO_TABS[1];

  return (
    <section
      id="demo"
      className="py-24 sm:py-28 bg-[#0B1224] text-white relative overflow-hidden"
    >
      {/* Subtle luxury background atmosphere */}
      <div className="pointer-events-none absolute -top-40 left-1/4 w-[520px] h-[520px] rounded-full bg-blue-600/15 blur-3xl" />
      <div className="pointer-events-none absolute -bottom-44 right-1/6 w-[440px] h-[440px] rounded-full bg-amber-500/10 blur-3xl" />

      <div className="relative max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 space-y-12">
        {/* Section Heading */}
        <div className="max-w-3xl mx-auto text-center space-y-4">
          <div className="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-white/10 border border-white/15 text-xs font-extrabold uppercase tracking-wider text-blue-200">
            <Radio className="w-3.5 h-3.5 text-emerald-400" />
            Démonstration interactive du système Watillo
          </div>
          <h2 className="text-3xl sm:text-5xl font-black tracking-tight text-white leading-[1.1]">
            Une discipline que vos équipes adoptent d’elles-mêmes.
          </h2>
          <p className="text-sm sm:text-base text-slate-300 leading-relaxed max-w-2xl mx-auto">
            Explorez les écrans réels utilisés chaque matin par les salariés et la direction. Testez ci-dessous nos véritables{' '}
            <strong className="text-white">Cartes de Ponctualité VIP</strong> et le barème complet sur 100 points.
          </p>
        </div>

        {/* Navigation Pills */}
        <div className="flex flex-wrap justify-center gap-2.5">
          {DEMO_TABS.map((tab) => {
            const active = tab.id === activeTab;
            return (
              <button
                key={tab.id}
                type="button"
                onClick={() => setActiveTab(tab.id)}
                className={`px-4 py-2.5 rounded-xl text-xs sm:text-sm font-bold transition-all cursor-pointer border ${
                  active
                    ? 'bg-gradient-to-r from-[#2563EB] to-[#1D4ED8] text-white border-blue-400/60 shadow-lg shadow-blue-600/30 -translate-y-0.5'
                    : 'bg-white/5 text-slate-300 border-white/10 hover:bg-white/10 hover:text-white'
                }`}
              >
                {tab.label}
              </button>
            );
          })}
        </div>

        {/* Main Interactive Stage */}
        <div
          key={activeTab}
          className="animate-reveal-up rounded-3xl bg-gradient-to-b from-slate-900/95 to-[#091020] border border-white/10 shadow-2xl p-6 sm:p-10 lg:p-12"
        >
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 lg:gap-12 items-center">
            {/* Left Copy & Interactive Controls */}
            <div className="lg:col-span-5 space-y-6">
              <div className="inline-flex items-center gap-2 px-3 py-1 rounded-lg bg-blue-500/15 border border-blue-400/30 text-[11px] font-bold uppercase tracking-wider text-blue-300">
                {currentSpec.tag}
              </div>

              <h3 className="text-2xl sm:text-3xl font-black text-white leading-tight">
                {currentSpec.title}
              </h3>

              <p className="text-sm sm:text-base text-slate-300 leading-relaxed">
                {currentSpec.summary}
              </p>

              <ul className="space-y-3 pt-1">
                {currentSpec.bullets.map((bullet, idx) => (
                  <li key={idx} className="flex items-start gap-3 text-xs sm:text-sm text-slate-200">
                    <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0 mt-0.5" />
                    <span>{bullet}</span>
                  </li>
                ))}
              </ul>

              {/* Interactive Tier Selector strictly inside VIP Card tab */}
              {activeTab === 'classement' && (
                <div className="pt-4 border-t border-white/10 space-y-2.5">
                  <div className="flex items-center justify-between text-[11px] font-bold uppercase tracking-wider text-slate-400">
                    <span>Tester un niveau de carte en direct :</span>
                    <span className="text-amber-300">4 grades réels</span>
                  </div>
                  <div className="grid grid-cols-2 sm:grid-cols-4 lg:grid-cols-2 gap-2">
                    {VIP_GRADE_OPTIONS.map((opt) => {
                      const selected = vipGrade === opt.key;
                      return (
                        <button
                          key={opt.key}
                          type="button"
                          onClick={() => setVipGrade(opt.key)}
                          className={`px-3 py-2 rounded-xl border text-left transition cursor-pointer ${
                            selected
                              ? 'bg-white/15 border-amber-400/70 text-white shadow-md'
                              : 'bg-white/5 border-white/10 text-slate-300 hover:bg-white/10'
                          }`}
                        >
                          <div className="text-xs font-extrabold">{opt.shortLabel}</div>
                          <div className="text-[10px] text-slate-400 font-mono">{opt.sub}</div>
                        </button>
                      );
                    })}
                  </div>
                </div>
              )}
            </div>

            {/* Right Interactive Visual Preview */}
            <div className="lg:col-span-7 flex justify-center">
              {activeTab === 'classement' && (
                <div className="w-full max-w-md space-y-4">
                  <VipPunctualityCard presetKey={vipGrade} interactiveBareme />

                  {/* Mini Podium matching Watillo mobile leaderboard */}
                  <div className="rounded-2xl bg-white/[0.04] border border-white/10 p-4 space-y-2.5">
                    <div className="flex items-center justify-between text-[11px] font-bold uppercase tracking-wider text-slate-400">
                      <span className="flex items-center gap-1.5 text-slate-300">
                        <Trophy className="w-3.5 h-3.5 text-amber-400" />
                        Podium Mensuel Équipe (Temps réel)
                      </span>
                      <span className="text-emerald-400">Calcul auto /100</span>
                    </div>

                    <div className="grid grid-cols-3 gap-2 text-xs">
                      {(['Irréprochable', 'Exemplaire', 'Régulier'] as VipGradeKey[]).map((key, idx) => {
                        const preset = VIP_CARD_PRESETS[key];
                        const isSelected = vipGrade === key;
                        return (
                          <button
                            key={key}
                            type="button"
                            onClick={() => setVipGrade(key)}
                            className={`p-2.5 rounded-xl border text-left transition cursor-pointer ${
                              isSelected
                                ? 'bg-white/10 border-blue-400/60'
                                : 'bg-white/[0.03] border-white/10 hover:bg-white/[0.07]'
                            }`}
                          >
                            <div className="flex items-center justify-between">
                              <span className="font-mono text-[10px] font-bold text-slate-400">
                                #{idx + 1}
                              </span>
                              <span
                                className="text-xs font-black font-mono"
                                style={{ color: preset.accent }}
                              >
                                {preset.score}
                              </span>
                            </div>
                            <div className="text-[11px] font-bold text-white truncate mt-1">
                              {preset.holderName}
                            </div>
                            <div className="text-[9px] text-slate-400 truncate">
                              {preset.grade}
                            </div>
                          </button>
                        );
                      })}
                    </div>
                  </div>
                </div>
              )}

              {activeTab === 'mobile' && (
                <div className="w-full max-w-sm rounded-[2rem] bg-gradient-to-b from-slate-800 to-slate-900 p-3 border border-white/15 shadow-2xl">
                  <div className="rounded-[1.6rem] bg-[#F4F7FD] text-slate-900 p-5 space-y-4">
                    <div className="flex items-center justify-between">
                      <div>
                        <span className="text-[10px] font-extrabold uppercase tracking-wider text-[#1D4ED8]">
                          Watillo Salarié
                        </span>
                        <h4 className="text-sm font-black text-slate-900">
                          Bonjour, Aminata Koné
                        </h4>
                      </div>
                      <span className="px-2.5 py-1 rounded-full bg-emerald-100 text-emerald-800 text-[10px] font-extrabold border border-emerald-200 flex items-center gap-1">
                        <Wifi className="w-3 h-3" /> Zone validée
                      </span>
                    </div>

                    <div className="p-4 rounded-2xl bg-white border border-slate-200/80 shadow-sm space-y-3">
                      <div className="flex items-center justify-between text-xs">
                        <span className="font-bold text-slate-600 flex items-center gap-1.5">
                          <MapPin className="w-3.5 h-3.5 text-[#1D4ED8]" />
                          Siège • Ouagadougou
                        </span>
                        <span className="font-mono font-black text-emerald-600">07:51:14</span>
                      </div>

                      <div className="rounded-xl bg-gradient-to-br from-[#0B1224] to-[#1D4ED8] text-white p-4 text-center space-y-2.5">
                        <div className="w-12 h-12 rounded-2xl bg-white/10 border border-white/20 flex items-center justify-center mx-auto">
                          <ScanFace className="w-6 h-6 text-emerald-300" />
                        </div>
                        <div className="text-xs font-extrabold">
                          Visage confirmé • Identité unique
                        </div>
                        <div className="text-[10px] text-blue-200">
                          Pointage enregistré en 0,8 seconde • Hors-ligne prêt
                        </div>
                      </div>

                      <div className="flex items-center justify-between pt-1 text-[11px]">
                        <span className="text-slate-500 font-semibold">Statut du jour</span>
                        <span className="font-extrabold text-emerald-700 bg-emerald-50 px-2.5 py-0.5 rounded-full border border-emerald-200">
                          À l’heure (+9 min d’avance)
                        </span>
                      </div>
                    </div>

                    <div className="grid grid-cols-2 gap-2 text-[11px]">
                      <div className="p-3 rounded-xl bg-white border border-slate-200/80">
                        <div className="text-slate-500 font-semibold">Appareil lié</div>
                        <div className="font-extrabold text-slate-900 mt-0.5 flex items-center gap-1">
                          <Smartphone className="w-3 h-3 text-[#1D4ED8]" /> Vérifié
                        </div>
                      </div>
                      <div className="p-3 rounded-xl bg-white border border-slate-200/80">
                        <div className="text-slate-500 font-semibold">Horloge satellite</div>
                        <div className="font-extrabold text-emerald-700 mt-0.5 flex items-center gap-1">
                          <Lock className="w-3 h-3" /> Inviolable
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {activeTab === 'cockpit' && (
                <div className="w-full max-w-lg rounded-2xl bg-white text-slate-900 border border-slate-200 shadow-2xl overflow-hidden">
                  <div className="px-5 py-3.5 bg-slate-50 border-b border-slate-200 flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      <span className="w-2.5 h-2.5 rounded-full bg-emerald-500 animate-pulse" />
                      <span className="text-xs font-black text-slate-900">
                        Cockpit Direction • En direct (08:04)
                      </span>
                    </div>
                    <span className="text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-blue-50 text-[#1D4ED8] border border-blue-200">
                      3 sites actifs
                    </span>
                  </div>

                  <div className="p-5 space-y-4">
                    <div className="grid grid-cols-3 gap-2.5 text-center">
                      <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200">
                        <div className="text-xl font-black text-emerald-700">23 / 25</div>
                        <div className="text-[10px] font-bold text-emerald-900 uppercase">Au poste</div>
                      </div>
                      <div className="p-3 rounded-xl bg-amber-50 border border-amber-200">
                        <div className="text-xl font-black text-amber-700">1</div>
                        <div className="text-[10px] font-bold text-amber-900 uppercase">En retard</div>
                      </div>
                      <div className="p-3 rounded-xl bg-blue-50 border border-blue-200">
                        <div className="text-xl font-black text-[#1D4ED8]">1</div>
                        <div className="text-[10px] font-bold text-blue-950 uppercase">En congé validé</div>
                      </div>
                    </div>

                    <div className="space-y-2 text-xs">
                      <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-center justify-between">
                        <div>
                          <div className="font-bold text-slate-900">Ibrahim Traoré • Chantier Nord</div>
                          <div className="text-[11px] text-slate-500">Reconnaissance faciale • Zone GPS OK</div>
                        </div>
                        <span className="font-mono font-extrabold text-emerald-700 bg-emerald-100 px-2 py-0.5 rounded-md">
                          07:49
                        </span>
                      </div>

                      <div className="p-3 rounded-xl bg-amber-50/70 border border-amber-200 flex items-center justify-between">
                        <div>
                          <div className="font-bold text-slate-900">Salif Kaboré • Boutique Centre</div>
                          <div className="text-[11px] text-amber-800 font-medium">
                            Arrivé avec 14 min de retard • Motif reçu
                          </div>
                        </div>
                        <span className="font-mono font-extrabold text-amber-700 bg-amber-100 px-2 py-0.5 rounded-md">
                          08:14
                        </span>
                      </div>

                      <div className="p-3 rounded-xl bg-rose-50 border border-rose-200 flex items-center justify-between">
                        <div className="flex items-start gap-2.5">
                          <ShieldAlert className="w-4 h-4 text-rose-600 shrink-0 mt-0.5" />
                          <div>
                            <div className="font-extrabold text-rose-900">
                              Tentative hors périmètre bloquée
                            </div>
                            <div className="text-[11px] text-rose-700">
                              Pointage rejeté à 2,4 km du site + alerte dirigeant
                            </div>
                          </div>
                        </div>
                        <span className="text-[10px] font-black text-rose-700 uppercase">Bloqué</span>
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {activeTab === 'justif' && (
                <div className="w-full max-w-lg rounded-2xl bg-white text-slate-900 border border-slate-200 shadow-2xl p-6 space-y-4">
                  <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                    <div className="flex items-center gap-2">
                      <MessageSquareText className="w-4 h-4 text-[#1D4ED8]" />
                      <span className="text-xs font-black uppercase tracking-wider text-slate-700">
                        Arbitrage Retards & Permissions
                      </span>
                    </div>
                    <span className="text-[10px] font-extrabold text-emerald-700 bg-emerald-50 border border-emerald-200 px-2.5 py-0.5 rounded-full">
                      100 % Textuel • Sans photo
                    </span>
                  </div>

                  <div className="p-4 rounded-2xl bg-slate-50 border border-slate-200 space-y-3">
                    <div className="flex items-center justify-between">
                      <div>
                        <p className="text-sm font-black text-slate-900">Salif Kaboré</p>
                        <p className="text-xs text-slate-500">Boutique Centre • Arrivé à 08:14 (+14 min)</p>
                      </div>
                      <span className="text-xs font-extrabold text-amber-700 bg-amber-100 px-2.5 py-1 rounded-lg">
                        En attente
                      </span>
                    </div>

                    <div className="p-3 rounded-xl bg-white border border-slate-200 text-xs text-slate-700 italic leading-relaxed">
                      « Patron, forte pluie sur l’avenue Charles de Gaulle et déviation chantier. J’ai déposé le colis client au passage avant d’arriver. »
                    </div>

                    <div className="grid grid-cols-2 gap-2.5 pt-1">
                      <div className="py-2 px-3 rounded-xl bg-emerald-600 text-white text-xs font-extrabold text-center">
                        Accepter (Neutre sur prime)
                      </div>
                      <div className="py-2 px-3 rounded-xl bg-rose-50 border border-rose-200 text-rose-700 text-xs font-extrabold text-center">
                        Refuser (+14 min comptées)
                      </div>
                    </div>
                  </div>

                  <div className="p-3.5 rounded-xl bg-blue-50/70 border border-blue-200 flex items-center justify-between text-xs">
                    <span className="font-bold text-slate-800 flex items-center gap-2">
                      <Clock className="w-4 h-4 text-[#1D4ED8]" />
                      Congé approuvé • Mariama Diallo (3 jours)
                    </span>
                    <span className="font-extrabold text-[#1D4ED8]">Auto-neutralisé</span>
                  </div>
                </div>
              )}

              {activeTab === 'export' && (
                <div className="w-full max-w-lg rounded-2xl bg-white text-slate-900 border border-slate-200 shadow-2xl overflow-hidden">
                  <div className="px-5 py-4 bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] text-white flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      <FileSpreadsheet className="w-4 h-4" />
                      <span className="text-xs font-black tracking-wide">
                        SYNTHÈSE PAIE MENSUELLE • NOVEMBRE
                      </span>
                    </div>
                    <span className="text-[10px] font-extrabold bg-white/20 px-2 py-0.5 rounded">
                      .XLSX & .PDF
                    </span>
                  </div>

                  <div className="p-5 space-y-4">
                    <div className="overflow-x-auto">
                      <table className="w-full text-left text-xs">
                        <thead>
                          <tr className="border-b border-slate-200 text-[10px] uppercase tracking-wider text-slate-500">
                            <th className="pb-2 font-extrabold">Collaborateur</th>
                            <th className="pb-2 font-extrabold">Présent</th>
                            <th className="pb-2 font-extrabold">Retard réel</th>
                            <th className="pb-2 font-extrabold">Score VIP</th>
                          </tr>
                        </thead>
                        <tbody className="divide-y divide-slate-100">
                          <tr>
                            <td className="py-2.5 font-bold text-slate-900">Aminata Koné</td>
                            <td className="py-2.5 font-mono">22j / 22</td>
                            <td className="py-2.5 font-mono text-emerald-700 font-bold">0 min</td>
                            <td className="py-2.5 font-extrabold text-amber-600">100 (Black)</td>
                          </tr>
                          <tr>
                            <td className="py-2.5 font-bold text-slate-900">Ibrahim Traoré</td>
                            <td className="py-2.5 font-mono">22j / 22</td>
                            <td className="py-2.5 font-mono text-blue-700 font-bold">6 min</td>
                            <td className="py-2.5 font-extrabold text-[#1D4ED8]">94 (Platinum)</td>
                          </tr>
                          <tr>
                            <td className="py-2.5 font-bold text-slate-900">Salif Kaboré</td>
                            <td className="py-2.5 font-mono">20j / 22</td>
                            <td className="py-2.5 font-mono text-rose-600 font-bold">142 min</td>
                            <td className="py-2.5 font-extrabold text-rose-600">61 (Alerte)</td>
                          </tr>
                        </tbody>
                      </table>
                    </div>

                    <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 flex items-center justify-between text-xs">
                      <span className="font-bold text-emerald-900 flex items-center gap-1.5">
                        <ShieldCheck className="w-4 h-4 text-emerald-600" />
                        Audit infalsifiable prêt pour votre comptable
                      </span>
                      <span className="font-extrabold text-emerald-700">1 clic</span>
                    </div>
                  </div>
                </div>
              )}
            </div>
          </div>
        </div>

        {/* Clean App Download Ribbon inside showcase */}
        <div className="rounded-2xl bg-white/[0.04] border border-white/10 px-6 py-4 flex flex-col md:flex-row items-center justify-between gap-4">
          <div className="flex items-center gap-3 text-center md:text-left">
            <div className="w-10 h-10 rounded-xl bg-blue-500/15 border border-blue-400/30 flex items-center justify-center shrink-0">
              <BellRing className="w-5 h-5 text-blue-300" />
            </div>
            <div>
              <p className="text-sm font-extrabold text-white">
                Déploiement immédiat sur les téléphones Android de votre entreprise
              </p>
              <p className="text-xs text-slate-400">
                Téléchargez l’app salarié ou l’app Gérant en 30 secondes dès que votre compte est prêt.
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center justify-center gap-2.5">
            <a
              href="/apk/watillo-employe.apk"
              download
              className="px-4 py-2 rounded-xl bg-white/10 hover:bg-white/15 border border-white/15 text-xs font-extrabold text-white flex items-center gap-2 transition"
            >
              <Download className="w-3.5 h-3.5 text-emerald-400" />
              APK Salarié (Watillo)
            </a>
            <a
              href="/apk/watillo-gerant.apk"
              download
              className="px-4 py-2 rounded-xl bg-amber-500/15 hover:bg-amber-500/25 border border-amber-400/40 text-xs font-extrabold text-amber-200 flex items-center gap-2 transition"
            >
              <Download className="w-3.5 h-3.5 text-amber-300" />
              APK Watillo Gérant
            </a>
          </div>
        </div>
      </div>
    </section>
  );
}
