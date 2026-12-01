import { PLANS_LIST, SHARED_PLATFORM_FEATURES, type PlanId } from '@/lib/plans';

export interface AwarenessScenario {
  id: 'none' | 'paper' | 'terminal';
  tabLabel: string;
  headline: string;
  hiddenLeak: string;
  description: string;
  realityMetrics: { label: string; value: string }[];
}

export interface WhyMonitorPoint {
  number: string;
  badge: string;
  title: string;
  description: string;
}

export interface ComparisonRow {
  criterion: string;
  none: string;
  paper: string;
  terminal: string;
  watillo: string;
}

export interface SectorCase {
  id: string;
  tabLabel: string;
  sector: string;
  size: string;
  headline: string;
  before: string;
  after: string;
  metrics: { label: string; value: string }[];
}

export interface ClientReview {
  id: string;
  initials: string;
  name: string;
  role: string;
  company: string;
  city: string;
  teamSize: string;
  quote: string;
  impactMetric: string;
}

export interface PricingPlanCard {
  id: PlanId;
  badge?: string;
  name: string;
  range: string;
  subtitle: string;
  price: string;
  unitNote: string;
  ctaLabel: string;
  highlighted?: boolean;
}

export interface FaqItem {
  question: string;
  answer: string;
}

export function formatFcfa(amount: number): string {
  return Math.round(amount)
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
}

export { SHARED_PLATFORM_FEATURES };

export const AWARENESS_SCENARIOS: AwarenessScenario[] = [
  {
    id: 'none',
    tabLabel: 'Vous gérez « à la confiance »',
    headline: 'Le coût caché des 15 minutes tolérées sans preuve',
    hiddenLeak: '≈ 11 h / mois perdues par agent',
    description:
      'Vous n’avez ni cahier ni badgeuse ? En apparence tout va bien. En réalité, 15 minutes de retard le matin et 15 minutes d’avance le soir représentent sur 10 salariés l’équivalent d’un mois de salaire payé à vide — pendant que vos collaborateurs les plus ponctuels perdent patience.',
    realityMetrics: [
      { label: 'Retard moyen non mesuré', value: '+22 min / jour' },
      { label: 'Ressenti des meilleurs agents', value: 'Démotivation silencieuse' },
      { label: 'Preuve en fin de mois', value: 'Aucune donnée opposable' },
    ],
  },
  {
    id: 'paper',
    tabLabel: 'Vous utilisez un cahier / fichier',
    headline: 'Des feuilles faciles à signer pour un collègue absent',
    hiddenLeak: '2 à 3 jours de ressaisie comptable',
    description:
      'Entre les heures d’arrivée recopiées à la hâte, un collègue complaisant qui note « 07h58 » pour un ami arrivé à 08h40, et les ratures illisibles, votre responsable passe des heures à déchiffrer la fin de mois — sans jamais pouvoir trancher calmement un litige.',
    realityMetrics: [
      { label: 'Triche entre collègues', value: 'Impossible à détecter' },
      { label: 'Visibilité quand vous sortez', value: 'Zéro (papier sur place)' },
      { label: 'Édition de la paie', value: 'Saisie manuelle risquée' },
    ],
  },
  {
    id: 'terminal',
    tabLabel: 'Vous avez un boîtier mural',
    headline: '500 000 FCFA bloqués sur un mur au moindre délestage',
    hiddenLeak: 'Inutile hors du siège et sur chantiers',
    description:
      'Capteurs d’empreinte encrassés par la poussière, coupure électrique qui bloque la file le matin, prêt de badge à l’entrée et impossible à déployer sur un chantier ou une nouvelle agence sans payer un nouvel appareil et son câblage.',
    realityMetrics: [
      { label: 'Coupure réseau / courant', value: 'Boîtier souvent coupé' },
      { label: 'Équipes terrain & multisites', value: 'Hors périmètre' },
      { label: 'Adhésion des équipes', value: 'Pression froide sans récompense' },
    ],
  },
];

export const WHY_TRACK_POINTS: WhyMonitorPoint[] = [
  {
    number: '01',
    badge: 'Équité interne',
    title: 'Protéger vos meilleurs collaborateurs de l’injustice',
    description:
      'Quand le collaborateur exemplaire de 07h45 touche exactement la même considération que celui qui glisse régulièrement après 08h20, il finit par relâcher ses efforts. Mesurer justement la présence défend d’abord ceux qui portent votre entreprise.',
  },
  {
    number: '02',
    badge: 'Double levier RH',
    title: 'Cumuler motivation par le mérite et fermeté chiffrée',
    description:
      'Vous ne subissez plus le choix entre « laisser couler » et « crier le matin ». Vous gratifiez vos meilleurs profils avec leur Carte de Ponctualité VIP et ses trophées — tout en gardant des minutes exactes et opposables pour justifier primes ou retenues.',
  },
  {
    number: '03',
    badge: 'Pilotage à distance',
    title: 'Savoir dès 08h05 si vos sites ont ouvert à l’heure',
    description:
      'En déplacement, sur un autre chantier ou en rendez-vous client, votre smartphone vous montre en temps réel qui a réellement démarré son poste — sans devoir appeler trois chefs d’équipe pour vérifier.',
  },
  {
    number: '04',
    badge: 'Rentabilité directe',
    title: 'Récupérer les heures évaporées avant qu’elles ne pèsent sur vos marges',
    description:
      'Sur une PME de 15 à 40 personnes, supprimer les retards habituels et les fins de journée anticipées redonne immédiatement plusieurs centaines d’heures productives par an — bien au-delà du prix d’un abonnement mensuel.',
  },
  {
    number: '05',
    badge: 'Paie apaisée',
    title: 'Clore définitivement les discussions émotionnelles de fin de mois',
    description:
      'Fini les « Patron, j’étais là à 8h ! ». Chaque arrivée, départ et justificatif approuvé est horodaté sans photo stockée : vos retenues ou primes d’assiduité deviennent factuelles, calmes et indiscutables.',
  },
  {
    number: '06',
    badge: 'Culture d’élite',
    title: 'Hisser votre entreprise aux standards des groupes structurés',
    description:
      'Des horaires tenus changent l’accueil client, l’ouverture des caisses et le respect des délais chantier. Watillo installe une discipline moderne et valorisante que vos partenaires remarquent immédiatement.',
  },
];

export const COMPARISON_ROWS: ComparisonRow[] = [
  {
    criterion: 'Visibilité dirigeant en déplacement',
    none: 'Aucune certitude',
    paper: 'Uniquement sur site le soir',
    terminal: 'Limitée au boîtier mural',
    watillo: 'En direct sur votre smartphone (partout)',
  },
  {
    criterion: 'Investissement matériel initial',
    none: '0 F (coût caché en retards)',
    paper: 'Registres à racheter',
    terminal: '350 000 – 800 000 FCFA / site',
    watillo: '0 FCFA (smartphones existants)',
  },
  {
    criterion: 'Pointage par un collègue complice',
    none: 'Impossible à prouver',
    paper: 'Signature de complaisance fréquente',
    terminal: 'Badge ou code facilement prêté',
    watillo: 'Bloqué par empreinte faciale + périmètre site',
  },
  {
    criterion: 'Coupure électrique ou absence de réseau',
    none: 'Aucune trace fiable',
    paper: 'Aucune vérification d’heure',
    terminal: 'Boîtier hors ligne ou éteint',
    watillo: 'Mode hors-ligne certifié par heure satellite',
  },
  {
    criterion: 'Impact psychologique sur l’équipe',
    none: 'Tolérance perçue comme faiblesse',
    paper: 'Méfiance et ratures',
    terminal: 'Contrôle froid sans reconnaissance',
    watillo: 'Cartes VIP motivantes + arbitrage objectif',
  },
  {
    criterion: 'Préparation de la paie mensuelle',
    none: 'Estimation approximative',
    paper: '2 à 3 jours de saisie manuelle',
    terminal: 'Extraction clé USB fastidieuse',
    watillo: 'Export Excel & PDF prêt en 1 clic',
  },
];

export const SECTOR_TRANSFORMATIONS: SectorCase[] = [
  {
    id: 'btp',
    tabLabel: 'BTP, Chantiers & Mines',
    sector: 'BTP, Génie Civil & Chantiers Multisites',
    size: '25 à 120 ouvriers & chefs de chantier',
    headline: 'Zéro boîtier sur chantier ouvert, zéro présence fictive sur vos parcelles',
    before:
      'Le pointage dépendait du cahier tenu par un chef d’équipe : impossible de savoir à quelle heure l’équipe démarrait réellement sans visiter le terrain, et impossible de poser une badgeuse électrique sur une zone en construction.',
    after:
      'Un périmètre GPS est tracé en 30 secondes autour de chaque chantier. Les arrivées fonctionnent même sans connexion Internet, les équipes ne peuvent plus pointer pour un absent, et le dépannage sur site reste tracé en cas de téléphone déchargé.',
    metrics: [
      { label: 'Matériel acheté', value: '0 FCFA' },
      { label: 'Retards matinaux', value: '-74 % dès S2' },
      { label: 'Clôture pointage paie', value: '12 min / mois' },
    ],
  },
  {
    id: 'sante',
    tabLabel: 'Cliniques & Laboratoires',
    sector: 'Cliniques, Officines & Établissements de Santé',
    size: '12 à 65 soignants, laborantins & accueil',
    headline: 'Des relèves de garde respectées à la minute, même sous dalle béton',
    before:
      'Les prises de service très tôt le matin ou les gardes de nuit créaient des flottements à l’accueil et des discussions tendues au moment d’équilibrer les primes d’astreinte ou les permissions.',
    after:
      'Même au sous-sol ou en laboratoire où le signal GPS faiblit, la borne Wi-Fi du bâtiment valide instantanément la présence. Les congés et permissions validés sont déduits automatiquement des statistiques de retard.',
    metrics: [
      { label: 'Sous dalle béton', value: 'Validation Wi-Fi' },
      { label: 'Litiges d’heures de garde', value: '0 contestation' },
      { label: 'Confidentialité médicale', value: 'Zéro photo stockée' },
    ],
  },
  {
    id: 'commerce',
    tabLabel: 'Commerce, Restos & Agences',
    sector: 'Boutiques, Restauration, Banques & Cabinets',
    size: '5 à 45 vendeurs, caissiers & équipiers',
    headline: 'Votre boutique ouvre à l’heure promise aux clients, même quand vous voyagez',
    before:
      'Lorsque le gérant était en livraison ou chez un fournisseur, l’ouverture dérapait régulièrement de 15 à 30 minutes et le premier client attendait devant le rideau fermé sans que la direction ne le sache.',
    after:
      'Une notification alerte le dirigeant en temps réel dès la première arrivée sur site. Les meilleurs vendeurs visent la Carte VIP Black Edition et les primes d’assiduité deviennent un challenge sain et transparent.',
    metrics: [
      { label: 'Ouverture à l’heure', value: '98,4 % des jours' },
      { label: 'Acceptation équipe', value: 'Forte (Cartes VIP)' },
      { label: 'Budget PME 1–15 agents', value: '5 000 – 10 000 F' },
    ],
  },
  {
    id: 'services',
    tabLabel: 'Écoles, Sécurité & Réseaux',
    sector: 'Écoles, Sociétés de Gardiennage & Holdings',
    size: '30 à 200+ enseignants, agents & superviseurs',
    headline: 'Un seul tableau de bord isolé pour piloter tous vos sites à coût fixe',
    before:
      'Consolidation chaotique entre plusieurs établissements, professeurs vacataires ou postes de garde de nuit, avec un budget explosif dès qu’il fallait équiper de nouveaux sites.',
    after:
      'Chaque site possède ses horaires, ses référents et son périmètre dans un seul cockpit central. Et quel que soit votre essor, le tarif reste définitivement bloqué à 15 000 FCFA/mois pour toute votre organisation.',
    metrics: [
      { label: 'Sites & agences gérés', value: 'Illimités' },
      { label: 'Plafond tarifaire', value: '15 000 F / mois max' },
      { label: 'Coût à 100 salariés', value: '150 F / salarié' },
    ],
  },
];

export const CLIENT_REVIEWS: ClientReview[] = [
  {
    id: 'barouba-btp',
    initials: 'MO',
    name: 'Moussa Ouédraogo',
    role: 'Directeur des Opérations',
    company: 'Sahel Bâtiment & Travaux',
    city: 'Ouagadougou',
    teamSize: '42 collaborateurs • 4 chantiers',
    quote:
      'Avant Watillo, on payait régulièrement des journées complètes alors que certaines équipes n’étaient sur parcelle qu’à 08h35. En deux semaines, la simple présence de l’application et le challenge des cartes VIP ont recadré nos départs de chantier — sans acheter la moindre badgeuse.',
    impactMetric: '-18 h de retard / semaine récupérées',
  },
  {
    id: 'clinique-esperance',
    initials: 'AK',
    name: 'Dr Aminata Koné',
    role: 'Directrice Générale',
    company: 'Polyclinique La Grâce',
    city: 'Abidjan',
    teamSize: '19 soignants & administratif',
    quote:
      'Nos infirmiers travaillent au rez-de-chaussée comme au bloc sous dalle béton. Là où d’autres applis GPS bloquaient, la validation par le Wi-Fi interne passe en moins d’une seconde. Et surtout, les retenues comme les primes d’assiduité se règlent enfin sans aucune tension en réunion.',
    impactMetric: 'Paie bouclée en 15 min au lieu de 2 jours',
  },
  {
    id: 'distribution-dakar',
    initials: 'CS',
    name: 'Cheikh Sarr',
    role: 'Gérant Fondateur',
    company: 'Horizon Distribution & Agences',
    city: 'Dakar',
    teamSize: '11 équipiers • 2 boutiques',
    quote:
      'Je pensais que 11 personnes ne justifiaient pas un outil de pointage. Erreur : mes deux meilleurs vendeurs voulaient démissionner à cause du laxisme de trois collègues. Aujourd’hui, ils affichent fièrement leur Carte VIP Black Edition et tout le monde ouvre à 07h55 pile.',
    impactMetric: 'Ouverture ponctuelle passée de 62 % à 99 %',
  },
];

export const PRICING_PLANS: PricingPlanCard[] = PLANS_LIST.map((p) => ({
  id: p.id,
  badge: p.badge,
  name: p.name,
  range: p.headline,
  subtitle: p.subtitle,
  price: formatFcfa(p.priceFcfa),
  unitNote: p.unitNote,
  ctaLabel:
    p.id === 'starter'
      ? 'Essayer en Starter (1–5)'
      : p.id === 'croissance'
        ? 'Essayer en Croissance (6–15)'
        : 'Bloquer à 15 000 F (16+)',
  highlighted: p.id === 'croissance',
}));

export const FAQS: FaqItem[] = [
  {
    question: 'Les 3 packs (Starter, Croissance, Illimité) donnent-ils vraiment accès à toutes les fonctionnalités ?',
    answer:
      'Oui, exactement les mêmes fonctionnalités à 100 %. Dès le Pack Starter à 5 000 FCFA/mois, vous disposez de la reconnaissance faciale anti-doublon, du géofencing GPS + Wi-Fi sous dalle béton, des Cartes de Ponctualité VIP, du dépannage collègue sur site, du suivi temps réel, des justificatifs de retard, des congés et des exports paie Excel/PDF. Seul le nombre maximum de collaborateurs actifs évolue.',
  },
  {
    question: 'Nous n’utilisons aucune badgeuse ni cahier aujourd’hui : pourquoi démarrer maintenant ?',
    answer:
      'Parce que c’est justement sans outil objectif que les micro-retards grignotent votre rentabilité et découragent vos éléments les plus sérieux. Watillo réunit le meilleur des deux mondes : une récompense valorisante (Cartes VIP et trophées) et des relevés factuels horodatés si vous devez recadrer.',
  },
  {
    question: 'Un salarié peut-il pointer depuis son domicile ou envoyer un collègue pointer pour lui ?',
    answer:
      'Non. Chaque pointage exige la présence physique à l’intérieur de votre périmètre GPS ou sous le Wi-Fi du bâtiment, le téléphone enregistré du salarié et une vérification biométrique géométrique qui bloque tout doublon entre comptes. En cas de téléphone en panne, seul un dépannage face caméra sur site est autorisé et journalisé pour la direction.',
  },
  {
    question: 'Que se passe-t-il en cas de coupure d’électricité ou de perte de connexion Internet ?',
    answer:
      'Contrairement à un boîtier mural branché sur secteur, l’application continue de fonctionner sans réseau. Le pointage est scellé hors-ligne sur le smartphone avec l’horloge satellite infalsifiable, puis synchronisé automatiquement vers votre espace dirigeant dès le retour du signal.',
  },
  {
    question: 'Comment fonctionne le quota de collaborateurs pendant et après l’essai gratuit ?',
    answer:
      'Lors de votre création de compte, vous choisissez la taille de votre équipe (1–5 en Starter, 6–15 en Croissance, ou 16+ en Illimité). Votre espace applique directement cette limite à vos enrôlements. Dès que votre entreprise recrute, vous changez de formule à tout moment en 1 clic.',
  },
];
