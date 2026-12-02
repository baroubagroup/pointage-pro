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
      currentVersion: '1.2.6',
      versionCode: 18,
      minSupportedVersion: '1.2.6',
      isUpdateRequired: true,
      releaseDate: '2026-12-02',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=employe`,
      apkDirectUrl: `${baseUrl}/apk/watillo-employe.apk`,
      changelog: [
        'Moteur biométrique facial MLK_GEO_V3 (39 descripteurs canoniques + vivacité anti-photo)',
        'Vérification faciale directe obligatoire à la 1ère ouverture et à chaque pointage (si activée par la direction)',
        'Animation de démarrage Sceau Impulsion Prestige (#4 + #5) immédiate sans écran statique',
        'Ouverture directe du téléchargement APK depuis la notification de mise à jour'
      ]
    },
    managerApp: {
      name: 'Watillo Gérant (Application Dirigeant Android)',
      package: 'com.barouba.watillo_gerant',
      currentVersion: '1.2.4',
      versionCode: 7,
      minSupportedVersion: '1.2.4',
      releaseDate: '2026-12-02',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=gerant`,
      apkDirectUrl: `${baseUrl}/apk/watillo-gerant.apk`,
      changelog: [
        'Nouveau commutateur Scan Visage (Face ID) obligatoire au pointage (activé par défaut)',
        'Détection et remontée des alertes FACE_MISMATCH_PUNCH dans le barème Anti-Fraude',
        'Animation de démarrage Sceau Impulsion Prestige (#4 + #5) instantanée dès l\'ouverture',
        'Jetons cryptographiques WTL-XXXX-XXXX-XXXX & connexion stricte Email + Mot de passe'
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
