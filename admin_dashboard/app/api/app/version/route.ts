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
      currentVersion: '1.2.2',
      versionCode: 14,
      minSupportedVersion: '1.2.2',
      isUpdateRequired: true,
      releaseDate: '2026-11-29',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=employe`,
      apkDirectUrl: `${baseUrl}/apk/watillo-employe.apk`,
      changelog: [
        'Signalement anti-fraude SHA-256 immédiat vers le Gérant dès détection Fake GPS (+ file hors-ligne)',
        'Verrouillage visuel et technique strict 30 min avant l\'heure de début (ex: 06h30 pour 07h00)',
        'Bouclier Anti-Fraude GPS natif 6 couches sans faux positif sur ROM constructeur',
        'Enforcement strict du Wi-Fi BSSID d\'établissement selon la politique de sécurité'
      ]
    },
    managerApp: {
      name: 'Watillo Gérant (Application Dirigeant Android)',
      package: 'com.barouba.watillo_gerant',
      currentVersion: '1.2.0',
      versionCode: 3,
      minSupportedVersion: '1.0.0',
      releaseDate: '2026-11-29',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=gerant`,
      apkDirectUrl: `${baseUrl}/apk/watillo-gerant.apk`,
      changelog: [
        'Actions directes Anti-Fraude en 1 tap (Avertir par Push & Dissocier l\'appareil suspect)',
        'Agrégation directe Supabase 200 dernières alertes Anti-Fraude + vérification auto de mise à jour',
        'Prise en charge complète des 6 couches d\'alertes anti-fraude GPS & Root/Hook en temps réel',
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
