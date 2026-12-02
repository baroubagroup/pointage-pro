import React from 'react';

interface WatilloLogoProps {
  className?: string;
  color?: string;
  accentColor?: string;
  animated?: boolean;
}

/**
 * Emblème officiel WATILLO composé d'exactement 7 éléments géométriques (1 à 7).
 */
export function WatilloLogo({
  className = 'w-8 h-8',
  color = 'currentColor',
  accentColor,
  animated = false,
}: WatilloLogoProps) {
  const coreColor = accentColor || color;
  return (
    <svg
      viewBox="0 0 512 512"
      fill="none"
      className={className}
      aria-label="Logo Watillo 7 traits"
    >
      {animated && (
        <style>{`
          @keyframes watilloCentrifugeDraw {
            0% { stroke-dashoffset: 520; opacity: 0.2; }
            100% { stroke-dashoffset: 0; opacity: 1; }
          }
          @keyframes watilloPrestigeTilt {
            0% { opacity: 0; transform: perspective(500px) rotateY(-20deg) scale(0.86); }
            70% { opacity: 1; transform: perspective(500px) rotateY(4deg) scale(1.03); }
            100% { opacity: 1; transform: perspective(500px) rotateY(0deg) scale(1); }
          }
          .wtl-anim-group {
            transform-origin: center;
            animation: watilloPrestigeTilt 0.8s cubic-bezier(0.22, 1, 0.36, 1) forwards;
          }
          .wtl-anim-p {
            stroke-dasharray: 520;
            stroke-dashoffset: 520;
            animation: watilloCentrifugeDraw 0.55s cubic-bezier(0.22, 1, 0.36, 1) forwards;
          }
        `}</style>
      )}
      <g className={animated ? 'wtl-anim-group' : undefined}>
        {/* 1. Voûte supérieure externe */}
        <path
          d="M 130.5,165.8 A 148,174 0 0 1 381.5,165.8"
          stroke={color}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.45s' } : undefined}
        />
        {/* 2. Flanc latéral droit externe */}
        <path
          d="M 400.8,221.8 A 148,174 0 0 1 338.8,402.2"
          stroke={color}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.50s' } : undefined}
        />
        {/* 3. Arche gauche médiane */}
        <path
          d="M 191.3,364.8 A 110,132 0 0 1 218.4,134.0"
          stroke={color}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.32s' } : undefined}
        />
        {/* 4. Courbe droite médiane */}
        <path
          d="M 271.3,127.3 A 110,132 0 0 1 342.7,339.3"
          stroke={color}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.36s' } : undefined}
        />
        {/* 5. Boucle interne supérieure */}
        <path
          d="M 187.5,230.2 A 72,90 0 0 1 322.8,291.7"
          stroke={color}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.18s' } : undefined}
        />
        {/* 6. Courbe inférieure gauche */}
        <path
          d="M 248.5,347.5 A 72,90 0 0 1 186.1,279.8"
          stroke={color}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.22s' } : undefined}
        />
        {/* 7. Noyau central certifié */}
        <path
          d="M 261.0,228.0 C 260.0,260.0 254.0,284.0 244.0,304.0"
          stroke={coreColor}
          strokeWidth="26"
          strokeLinecap="round"
          className={animated ? 'wtl-anim-p' : undefined}
          style={animated ? { animationDelay: '0.05s' } : undefined}
        />
      </g>
    </svg>
  );
}
