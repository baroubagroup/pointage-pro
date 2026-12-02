import { NextRequest, NextResponse } from 'next/server';
import os from 'os';

function getLocalIp(): string {
  const interfaces = os.networkInterfaces();
  let localIp = '127.0.0.1';
  for (const name of Object.keys(interfaces)) {
    for (const iface of interfaces[name] || []) {
      if (iface.family === 'IPv4' && !iface.internal) {
        if (
          name.toLowerCase().includes('wi-fi') ||
          name.toLowerCase().includes('wlan') ||
          name.toLowerCase().includes('wireless')
        ) {
          return iface.address;
        } else if (localIp === '127.0.0.1') {
          localIp = iface.address;
        }
      }
    }
  }
  return localIp;
}

export async function GET(request: NextRequest) {
  const host = request.headers.get('host') || `${getLocalIp()}:3000`;
  const protocol = request.headers.get('x-forwarded-proto') || 'https';
  const baseUrl = `${protocol}://${host}`;

  return NextResponse.json({
    status: 'success',
    app: {
      name: 'Watillo (Application Collaborateur Android)',
      package: 'com.barouba.pointage_mobile',
      currentVersion: '1.2.5',
      versionCode: 17,
      minSupportedVersion: '1.2.5',
      isUpdateRequired: true,
      releaseDate: '2026-12-02',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=employe`,
      apkDirectUrl: `${baseUrl}/apk/watillo-employe.apk`,
      changelog: [
        'Support Multi-Entreprises complet avec sélecteur instantané et isolation par organisation',
        'Jetons d\'activation cryptographiques WTL-XXXX-XXXX-XXXX haute sécurité (correspondance exacte)',
        'Onglet Activité 100 % connecté aux données réelles + navigation de période fonctionnelle',
        'Cartes de Ponctualité VIP texturées carbone/métal & icônes vectorielles SVG haute netteté'
      ]
    },
    managerApp: {
      name: 'Watillo Gérant (Application Dirigeant Android)',
      package: 'com.barouba.watillo_gerant',
      currentVersion: '1.2.3',
      versionCode: 6,
      minSupportedVersion: '1.2.3',
      releaseDate: '2026-12-02',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=gerant`,
      apkDirectUrl: `${baseUrl}/apk/watillo-gerant.apk`,
      changelog: [
        'Connexion stricte et isolée par Email professionnel + Mot de passe (suppression de la liste publique)',
        'Correction du bouton Approuver uniquement affiché pour les demandes d\'auto-enrôlement',
        'Jetons cryptographiques WTL-XXXX-XXXX-XXXX & icônes vectorielles SVG',
        'Agrégation directe Supabase 200 dernières alertes Anti-Fraude + vérification auto de mise à jour',
        'Extraction native de liens Google Maps & Import Excel (.xlsx/.csv) universel'
      ]
    },
    serverTimeUtc: new Date().toISOString()
  }, {
    headers: {
      'Cache-Control': 'no-cache, no-store, must-revalidate',
      'Access-Control-Allow-Origin': '*'
    }
  });
}
