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
      currentVersion: '1.2.1',
      versionCode: 13,
      minSupportedVersion: '1.2.1',
      isUpdateRequired: true,
      releaseDate: '2026-11-29',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=employe`,
      apkDirectUrl: `${baseUrl}/apk/watillo-employe.apk`,
      changelog: [
        'Bouclier Anti-Fraude GPS natif 6 couches (Fake GPS, Root/Magisk, LSPosed, Frida, émulateurs)',
        'Vérification matérielle GNSS brute + divergence GPS/Réseau + détection téléportation',
        'Enforcement strict du Wi-Fi BSSID d\'établissement selon la politique de sécurité',
        'Canal push Android dédié pointagepro_urgent_alerts + annonces défilables',
        'Missions terrain ponctuelles, couloirs horaires dynamiques & reconnaissance faciale ML Kit'
      ]
    },
    managerApp: {
      name: 'Watillo Gérant (Application Dirigeant Android)',
      package: 'com.barouba.watillo_gerant',
      currentVersion: '1.1.0',
      versionCode: 2,
      minSupportedVersion: '1.0.0',
      releaseDate: '2026-11-29',
      apkDownloadUrl: `${baseUrl}/api/app/download?app=gerant`,
      apkDirectUrl: `${baseUrl}/apk/watillo-gerant.apk`,
      changelog: [
        'Prise en charge complète des 6 couches d\'alertes anti-fraude GPS & Root/Hook en temps réel',
        'Aperçu des annonces push défilable + diffusion FCM segmentée par site ou collaborateur',
        'Cockpit dirigeant temps réel + notifications push FCM dirigeant',
        'Extraction native de liens Google Maps pour Sites permanents & Missions terrain',
        'Import Excel (.xlsx) & CSV universel avec mappage intelligent des colonnes'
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
