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
      currentVersion: '1.2.4',
      versionCode: 16,
      minSupportedVersion: '1.2.4',
      isUpdateRequired: true,
      releaseDate: '2026-11-30',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=employe`,
      apkDirectUrl: `${baseUrl}/apk/watillo-employe.apk`,
      changelog: [
        'Notifications Push visibles et sonores même écran éteint / verrouillé (réveil d\'écran + canal public)',
        'Signalement anti-fraude SHA-256 immédiat vers le Gérant dès détection Fake GPS (+ file hors-ligne)',
        'Verrouillage visuel et technique strict 30 min avant l\'heure de début (ex: 06h30 pour 07h00)',
        'Bouclier Anti-Fraude GPS natif 6 couches sans faux positif sur ROM constructeur'
      ]
    },
    managerApp: {
      name: 'Watillo Gérant (Application Dirigeant Android)',
      package: 'com.barouba.watillo_gerant',
      currentVersion: '1.2.2',
      versionCode: 5,
      minSupportedVersion: '1.0.0',
      releaseDate: '2026-11-30',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=gerant`,
      apkDirectUrl: `${baseUrl}/apk/watillo-gerant.apk`,
      changelog: [
        'Notifications Push & Anti-Fraude visibles même écran éteint / verrouillé + exemption économie batterie',
        'Actions directes Anti-Fraude en 1 tap (Avertir par Push & Dissocier l\'appareil suspect)',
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
