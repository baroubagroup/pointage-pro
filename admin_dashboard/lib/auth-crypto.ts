export async function hashPasswordSha256(password: string, salt: string): Promise<string> {
  const payload = `watillo-v1:${salt.trim().toLowerCase()}:${password}`;
  if (typeof crypto !== 'undefined' && crypto.subtle) {
    const encoded = new TextEncoder().encode(payload);
    const digest = await crypto.subtle.digest('SHA-256', encoded);
    return Array.from(new Uint8Array(digest))
      .map((b) => b.toString(16).padStart(2, '0'))
      .join('');
  }
  throw new Error('Web Crypto API indisponible dans ce navigateur.');
}

export interface PasswordValidation {
  minLength: boolean;
  hasLetter: boolean;
  hasDigitOrSymbol: boolean;
  isValid: boolean;
}

export function validatePasswordStrength(password: string): PasswordValidation {
  const minLength = password.length >= 8;
  const hasLetter = /[a-zA-ZÀ-ÿ]/.test(password);
  const hasDigitOrSymbol = /[0-9!@#$%^&*()_+\-=[\]{};':"\\|,.<>/?]/.test(password);
  return {
    minLength,
    hasLetter,
    hasDigitOrSymbol,
    isValid: minLength && hasLetter && hasDigitOrSymbol,
  };
}

export function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

export function isValidEmail(email: string): boolean {
  return /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email.trim());
}

export function generateCanonicalOrgCode(orgName: string): string {
  const stopWords = new Set(['DE', 'DU', 'DES', 'LE', 'LA', 'LES', 'ET', 'AU', 'AUX', 'OF', 'THE', 'AND', 'SARL', 'SA', 'SAS', 'ONG']);
  const words = (orgName || 'WATILLO')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
    .replace(/[^a-zA-Z0-9\s]/g, '')
    .split(/\s+/)
    .filter((w) => w.length > 0 && !stopWords.has(w.toUpperCase()));

  let initials = '';
  if (words.length === 0) {
    initials = 'WTL';
  } else if (words.length === 1) {
    initials = words[0].slice(0, 3).toUpperCase();
  } else {
    initials = words.map((w) => w[0]).join('').slice(0, 4).toUpperCase();
  }
  if (initials.length < 2) initials = (initials + 'WTL').slice(0, 3);

  const charset = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  let entropy = '';
  if (typeof crypto !== 'undefined' && crypto.getRandomValues) {
    const bytes = new Uint8Array(5);
    crypto.getRandomValues(bytes);
    for (let i = 0; i < 5; i++) {
      entropy += charset[bytes[i] % charset.length];
    }
  } else {
    for (let i = 0; i < 5; i++) {
      entropy += charset[Math.floor(Math.random() * charset.length)];
    }
  }
  return `ORG-${initials}-${entropy}`;
}

export function generateSecureEnrollmentToken(): string {
  const charset = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  let raw = '';
  const webCrypto = typeof globalThis !== 'undefined' ? globalThis.crypto : undefined;
  if (webCrypto && typeof webCrypto.getRandomValues === 'function') {
    const bytes = new Uint8Array(12);
    webCrypto.getRandomValues(bytes);
    for (let i = 0; i < 12; i++) {
      raw += charset[bytes[i] % charset.length];
    }
  } else {
    for (let i = 0; i < 12; i++) {
      raw += charset[Math.floor(Math.random() * charset.length)];
    }
  }
  return `WTL-${raw.slice(0, 4)}-${raw.slice(4, 8)}-${raw.slice(8, 12)}`;
}
