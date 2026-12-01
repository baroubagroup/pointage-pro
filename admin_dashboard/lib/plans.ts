export type PlanId = 'starter' | 'croissance' | 'illimite';
export type EmployeeRange = '1-5' | '6-15' | '16+';

export interface PlanDefinition {
  id: PlanId;
  range: EmployeeRange;
  name: string;
  headline: string;
  priceFcfa: number;
  maxEmployees: number | null;
  badge?: string;
  subtitle: string;
  unitNote: string;
}

export const SHARED_PLATFORM_FEATURES: string[] = [
  'Pointage satellite (hors-ligne inclus) & validation Wi-Fi sous dalle béton',
  'Reconnaissance faciale géométrique MLK_GEO_V2 (≥ 90 %) anti-doublon inter-comptes',
  'Dépannage collègue 1:N sur site & réouverture exceptionnelle 1×/jour',
  'Cartes de Ponctualité VIP (Black, Platinum, Émeraude) & Classement sur 100 trophées',
  'Cockpit temps réel WebSocket, Onglet Sécurité SHA-256 & alertes réveil d’écran',
  'Arbitrage retards 100 % textuel (zéro photo stockée) & planning Congés / Missions',
  'Sites, chantiers & agences illimités dans un seul tableau de bord',
  'Exports paie mensuelle Excel & PDF en 1 clic sans limite de volume',
];

export const PLAN_CATALOG: Record<PlanId, PlanDefinition> = {
  starter: {
    id: 'starter',
    range: '1-5',
    name: 'Pack Starter',
    headline: '1 à 5 collaborateurs max',
    priceFcfa: 5000,
    maxEmployees: 5,
    badge: 'Idéal petites équipes',
    subtitle: 'Pour boutiques, officines, cabinets et agences de proximité.',
    unitNote: 'Toutes fonctionnalités incluses • Limité à 5 collaborateurs actifs',
  },
  croissance: {
    id: 'croissance',
    range: '6-15',
    name: 'Pack Croissance',
    headline: '6 à 15 collaborateurs max',
    priceFcfa: 10000,
    maxEmployees: 15,
    badge: 'Le plus choisi',
    subtitle: 'Pour PME, cliniques, restaurants, ateliers et commerces structurés.',
    unitNote: 'Toutes fonctionnalités incluses • Limité à 15 collaborateurs actifs',
  },
  illimite: {
    id: 'illimite',
    range: '16+',
    name: 'Pack Illimité',
    headline: '16 à 200+ collaborateurs',
    priceFcfa: 15000,
    maxEmployees: null,
    badge: 'Plafond Absolu',
    subtitle: 'Pour chantiers BTP, écoles, gardiennage, usines et réseaux multisites.',
    unitNote: 'Effectif illimité • Jamais plus de 15 000 FCFA/mois (150 F/salarié à 100)',
  },
};

export const PLANS_LIST: PlanDefinition[] = [
  PLAN_CATALOG.starter,
  PLAN_CATALOG.croissance,
  PLAN_CATALOG.illimite,
];

export function planFromParamOrRange(input?: string | null): PlanDefinition {
  const norm = (input || '').trim().toLowerCase();
  if (norm === 'starter' || norm === '1-5') return PLAN_CATALOG.starter;
  if (norm === 'croissance' || norm === '6-15') return PLAN_CATALOG.croissance;
  if (norm === 'illimite' || norm === '16+') return PLAN_CATALOG.illimite;
  return PLAN_CATALOG.starter;
}

export function resolveOrgPlan(securityConfig?: Record<string, any> | null): {
  plan: PlanDefinition;
  maxEmployees: number | null;
  trialActive: boolean;
  trialEndsAt: string | null;
} {
  const sc = securityConfig && typeof securityConfig === 'object' ? securityConfig : {};

  let plan: PlanDefinition = PLAN_CATALOG.illimite;
  if (sc.subscription_plan && sc.subscription_plan in PLAN_CATALOG) {
    plan = PLAN_CATALOG[sc.subscription_plan as PlanId];
  } else if (sc.employee_range === '1-5') {
    plan = PLAN_CATALOG.starter;
  } else if (sc.employee_range === '6-15') {
    plan = PLAN_CATALOG.croissance;
  } else if (sc.employee_range === '16+') {
    plan = PLAN_CATALOG.illimite;
  }

  let maxEmployees: number | null = plan.maxEmployees;
  if (sc.max_employees === null && plan.id === 'illimite') {
    maxEmployees = null;
  } else if (typeof sc.max_employees === 'number' && sc.max_employees > 0) {
    maxEmployees = sc.max_employees;
  }

  return {
    plan,
    maxEmployees,
    trialActive: sc.trial_active !== false,
    trialEndsAt: typeof sc.trial_ends_at === 'string' ? sc.trial_ends_at : null,
  };
}

export interface QuotaCheckResult {
  allowed: boolean;
  limit: number | null;
  currentActiveCount: number;
  remaining: number | null;
  plan: PlanDefinition;
  reason?: string;
}

export function checkEmployeeQuota(
  securityConfig: Record<string, any> | null | undefined,
  currentActiveCount: number,
  addingCount = 1
): QuotaCheckResult {
  const { plan, maxEmployees } = resolveOrgPlan(securityConfig);
  if (maxEmployees === null) {
    return {
      allowed: true,
      limit: null,
      currentActiveCount,
      remaining: null,
      plan,
    };
  }

  const remaining = Math.max(0, maxEmployees - currentActiveCount);
  const allowed = currentActiveCount + addingCount <= maxEmployees;

  return {
    allowed,
    limit: maxEmployees,
    currentActiveCount,
    remaining,
    plan,
    reason: allowed
      ? undefined
      : `Limite de votre ${plan.name} atteinte (${currentActiveCount} / ${maxEmployees} collaborateurs actifs). Passez au pack supérieur dans Paramètres → Abonnement pour enrôler davantage de collaborateurs.`,
  };
}
