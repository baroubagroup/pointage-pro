'use client';

import { useState } from 'react';
import { Award, CheckCircle2, Clock, Flame, ShieldCheck, Trophy } from 'lucide-react';

export type VipGradeKey = 'Irréprochable' | 'Exemplaire' | 'Régulier' | 'Hors cadence';

export interface VipCardPreset {
  grade: VipGradeKey;
  badge: string;
  edition: string;
  holderName: string;
  subtitle: string;
  score: number;
  punctualityPct: number;
  presencePct: number;
  rank: number;
  delta: number;
  grad: string;
  chipGrad: string;
  border: string;
  accent: string;
  goalText: string;
  progressColor: string;
}

export const VIP_CARD_PRESETS: Record<VipGradeKey, VipCardPreset> = {
  Irréprochable: {
    grade: 'Irréprochable',
    badge: 'Irréprochable',
    edition: 'BLACK EDITION VIP',
    holderName: 'Aminata Koné',
    subtitle: '+12 min avance moy. • 22j/22j à l’heure',
    score: 100,
    punctualityPct: 100,
    presencePct: 100,
    rank: 1,
    delta: 2,
    grad: 'linear-gradient(135deg, #070A12 0%, #151C2C 55%, #282012 100%)',
    chipGrad: 'linear-gradient(135deg, #FDE68A, #F59E0B, #B45309)',
    border: 'rgba(245, 158, 11, 0.85)',
    accent: '#FBBF24',
    goalText: 'Palier maximal atteint • Éligible prime',
    progressColor: '#F59E0B',
  },
  Exemplaire: {
    grade: 'Exemplaire',
    badge: 'Exemplaire',
    edition: 'PLATINUM SAPHIR',
    holderName: 'Ibrahim Traoré',
    subtitle: '+4 min avance moy. • 21j/22j conformes',
    score: 94,
    punctualityPct: 95,
    presencePct: 100,
    rank: 2,
    delta: 1,
    grad: 'linear-gradient(135deg, #0B132B 0%, #1E3A8A 55%, #0369A1 100%)',
    chipGrad: 'linear-gradient(135deg, #E0F2FE, #94A3B8, #38BDF8)',
    border: 'rgba(56, 189, 248, 0.85)',
    accent: '#7DD3FC',
    goalText: 'Objectif Black VIP : encore 6 trophées',
    progressColor: '#38BDF8',
  },
  Régulier: {
    grade: 'Régulier',
    badge: 'Régulier',
    edition: 'CARTE ÉMERAUDE',
    holderName: 'Moussa Diallo',
    subtitle: '2 retards tolérés • 3j congé approuvés exclus',
    score: 82,
    punctualityPct: 81,
    presencePct: 100,
    rank: 5,
    delta: 3,
    grad: 'linear-gradient(135deg, #064E3B 0%, #047857 55%, #059669 100%)',
    chipGrad: 'linear-gradient(135deg, #D1FAE5, #34D399, #059669)',
    border: 'rgba(52, 211, 153, 0.85)',
    accent: '#6EE7B7',
    goalText: 'Prochain palier : Exemplaire (90+)',
    progressColor: '#34D399',
  },
  'Hors cadence': {
    grade: 'Hors cadence',
    badge: 'Hors cadence',
    edition: 'ALERTE CADENCE',
    holderName: 'Salif K.',
    subtitle: '4 retards non justifiés • 95 min perdues',
    score: 61,
    punctualityPct: 58,
    presencePct: 86,
    rank: 14,
    delta: -3,
    grad: 'linear-gradient(135deg, #2B0912 0%, #7F1D1D 55%, #9F1239 100%)',
    chipGrad: 'linear-gradient(135deg, #FECDD3, #FB7185, #BE123C)',
    border: 'rgba(251, 113, 133, 0.85)',
    accent: '#FDA4AF',
    goalText: 'Passage requis en Régulier (75+) • Suivi RH',
    progressColor: '#FB7185',
  },
};

export function VipPunctualityCard({
  presetKey = 'Irréprochable',
  interactiveBareme = true,
  compact = false,
}: {
  presetKey?: VipGradeKey;
  interactiveBareme?: boolean;
  compact?: boolean;
}) {
  const [showBareme, setShowBareme] = useState(false);
  const v = VIP_CARD_PRESETS[presetKey];
  const uid = presetKey.replace(/[^a-zA-Z0-9]/g, '');

  return (
    <div
      className={`vip-shimmer-sheen relative overflow-hidden rounded-[24px] text-white border-[1.8px] shadow-2xl transition-all duration-300 ${
        compact ? 'p-4 space-y-2.5' : 'p-5 space-y-3.5'
      }`}
      style={{
        background: v.grad,
        borderColor: v.border,
      }}
    >
      {/* Texture tactile métal brossé, trame diagonale & filigrane biométrique Watillo */}
      <svg
        className="pointer-events-none absolute inset-0 w-full h-full"
        viewBox="0 0 420 260"
        preserveAspectRatio="none"
        aria-hidden="true"
      >
        <defs>
          <pattern
            id={`vip-weave-${uid}`}
            width="10"
            height="10"
            patternUnits="userSpaceOnUse"
            patternTransform="rotate(35)"
          >
            <line x1="0" y1="0" x2="0" y2="10" stroke="rgba(255,255,255,0.055)" strokeWidth="1.1" />
            <line x1="5" y1="0" x2="5" y2="10" stroke="rgba(0,0,0,0.22)" strokeWidth="1" />
            <circle cx="2.5" cy="5" r="0.65" fill="rgba(255,255,255,0.045)" />
          </pattern>
          <radialGradient id={`vip-glint-${uid}`} cx="22%" cy="18%" r="70%">
            <stop offset="0%" stopColor={v.accent} stopOpacity="0.22" />
            <stop offset="55%" stopColor="#FFFFFF" stopOpacity="0.04" />
            <stop offset="100%" stopColor="#000000" stopOpacity="0.24" />
          </radialGradient>
        </defs>
        <rect width="420" height="260" fill={`url(#vip-weave-${uid})`} />
        <rect width="420" height="260" fill={`url(#vip-glint-${uid})`} />
        {/* Arcs guillochés filigrane Watillo côté droit */}
        <g opacity="0.16" stroke={v.accent} fill="none" strokeLinecap="round">
          <path d="M315 210 C315 160, 385 160, 385 210" strokeWidth="1.5" />
          <path d="M300 212 C300 142, 400 142, 400 212" strokeWidth="1.2" />
          <path d="M285 214 C285 124, 415 124, 415 214" strokeWidth="1" />
          <path d="M330 208 C330 176, 370 176, 370 208" strokeWidth="1.6" />
        </g>
      </svg>
      <div
        className="pointer-events-none absolute inset-[5px] rounded-[19px] border border-white/10"
        aria-hidden="true"
      />
      {/* Ligne supérieure : Puce EMV métallique + Sans-contact NFC + Édition + Score /100 + Bouton ⓘ */}
      <div className="flex items-center justify-between gap-2 relative z-10">
        <div className="flex items-center gap-2 min-w-0">
          {/* Puce EMV réaliste */}
          <div
            className="w-[42px] h-[30px] rounded-[7px] border border-white/50 relative overflow-hidden shrink-0 shadow-inner"
            style={{ background: v.chipGrad }}
            aria-hidden="true"
          >
            <svg viewBox="0 0 44 32" className="w-full h-full">
              <line x1="0" y1="11" x2="44" y2="11" stroke="rgba(15,23,42,0.4)" strokeWidth="1.2" />
              <line x1="0" y1="21" x2="44" y2="21" stroke="rgba(15,23,42,0.4)" strokeWidth="1.2" />
              <line x1="15" y1="0" x2="15" y2="32" stroke="rgba(15,23,42,0.4)" strokeWidth="1.2" />
              <line x1="29" y1="0" x2="29" y2="32" stroke="rgba(15,23,42,0.4)" strokeWidth="1.2" />
            </svg>
          </div>

          {/* Ondes contactless */}
          <svg
            className="w-4 h-4 shrink-0 opacity-85"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2.2"
            strokeLinecap="round"
            aria-hidden="true"
          >
            <path d="M8.5 14.5A4 4 0 0 1 8.5 9.5" />
            <path d="M12 17a7.5 7.5 0 0 1 0-10" />
            <path d="M15.5 19.5a11 11 0 0 1 0-15" />
          </svg>

          <span
            className="px-2 py-0.5 rounded-full text-[9px] font-black tracking-wider border truncate"
            style={{
              backgroundColor: 'rgba(255,255,255,0.1)',
              borderColor: v.border,
              color: v.accent,
            }}
          >
            {v.edition}
          </span>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          <div
            className="px-2.5 py-1 rounded-[11px] bg-white/15 border text-xs font-black flex items-center gap-1.5 backdrop-blur-xs"
            style={{ borderColor: v.border }}
          >
            <Trophy className="w-3.5 h-3.5" style={{ color: v.accent }} />
            <span>{v.score} / 100</span>
          </div>

          {interactiveBareme && (
            <button
              type="button"
              onClick={() => setShowBareme((prev) => !prev)}
              aria-expanded={showBareme}
              aria-label="Afficher le barème détaillé"
              title="Voir comment ce score est calculé"
              className="w-7 h-7 rounded-full bg-white/15 hover:bg-white/30 border border-white/30 flex items-center justify-center text-white text-xs font-black cursor-pointer transition"
            >
              i
            </button>
          )}
        </div>
      </div>

      {/* Titulaire + Rang & Delta */}
      <div className="flex items-start justify-between gap-2 relative z-10">
        <div className="min-w-0 text-left">
          <div className="text-[9px] font-extrabold uppercase tracking-[1.4px] text-slate-300">
            CARTE DE PONCTUALITÉ
          </div>
          <div className="text-lg font-black leading-snug truncate text-white">{v.holderName}</div>
          <div className="text-[11px] font-bold" style={{ color: v.accent }}>
            {v.subtitle}
          </div>
        </div>

        <div className="text-right shrink-0">
          <div className="text-xs font-black text-white">Rang #{v.rank}</div>
          <span
            className={`mt-1 inline-block px-2 py-0.5 rounded-md text-[10px] font-black ${
              v.delta > 0
                ? 'bg-emerald-500/25 text-emerald-300'
                : 'bg-rose-500/30 text-rose-200'
            }`}
          >
            {v.delta > 0 ? `▲ +${v.delta}` : `▼ ${v.delta}`}
          </span>
        </div>
      </div>

      {/* Pastilles d'indicateurs réels */}
      {!compact && (
        <div className="flex flex-wrap gap-1.5 relative z-10 text-[10px] font-extrabold">
          <span className="px-2 py-0.5 rounded-full bg-white/10 border border-white/15 inline-flex items-center gap-1">
            <Clock className="w-3 h-3" style={{ color: v.accent }} />
            Ponctualité {v.punctualityPct} %
          </span>
          <span className="px-2 py-0.5 rounded-full bg-white/10 border border-white/15 inline-flex items-center gap-1">
            <CheckCircle2 className="w-3 h-3 text-emerald-300" />
            Présence {v.presencePct} %
          </span>
          <span className="px-2 py-0.5 rounded-full bg-white/10 border border-white/15 inline-flex items-center gap-1">
            <ShieldCheck className="w-3 h-3 text-sky-300" />
            Congés exclus
          </span>
        </div>
      )}

      {/* Jauge de palier */}
      <div className="p-2.5 rounded-[14px] bg-black/30 border border-white/15 space-y-1.5 relative z-10 text-left">
        <div className="flex items-center justify-between gap-2 text-[11px]">
          <span className="font-black text-white inline-flex items-center gap-1">
            {v.grade === 'Irréprochable' ? (
              <Award className="w-3.5 h-3.5 text-amber-300" />
            ) : v.grade === 'Exemplaire' ? (
              <Flame className="w-3.5 h-3.5 text-sky-300" />
            ) : null}
            <span>{v.badge}</span>
          </span>
          <span className="text-[10.5px] font-bold" style={{ color: v.accent }}>
            {v.goalText}
          </span>
        </div>
        <div className="w-full h-[7px] rounded-full bg-white/15 overflow-hidden">
          <div
            className="h-full rounded-full transition-all duration-500"
            style={{
              width: `${Math.max(8, Math.min(100, v.score))}%`,
              backgroundColor: v.progressColor,
            }}
          />
        </div>
      </div>

      {/* Pop-up barème raffiné inline au clic sur ⓘ */}
      {interactiveBareme && showBareme && (
        <div className="p-3 rounded-2xl bg-slate-950/95 border border-white/25 text-[11px] text-slate-200 space-y-1.5 text-left relative z-10 animate-fadeIn">
          <p className="font-black text-white">Barème transparent sur 100 trophées max :</p>
          <p>• Base : <strong>85 pts ponctualité + 15 pts présence</strong> (malus illimité si gros retards).</p>
          <p>• Matin : avant/à l’heure = <strong>100 %</strong> • tolérance = <strong>80 %</strong> • hors tolérance = pénalité progressive.</p>
          <p>• Congés et missions approuvés par le gérant : <strong>aucune pénalité</strong>.</p>
        </div>
      )}
    </div>
  );
}
