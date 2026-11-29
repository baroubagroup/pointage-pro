import { NextRequest, NextResponse } from 'next/server';

export async function GET(request: NextRequest) {
  try {
    const appTarget = request.nextUrl.searchParams.get('app')?.toLowerCase();
    const isGerant = appTarget === 'gerant';
    const staticApkPath = isGerant ? '/apk/watillo-gerant.apk' : '/apk/watillo-employe.apk';

    // Redirection CDN directe vers public/apk/*.apk pour éviter d'embarquer 134 Mo dans la fonction serverless
    return NextResponse.redirect(new URL(staticApkPath, request.url), { status: 307 });
  } catch (error) {
    return NextResponse.json(
      { error: "Erreur lors du téléchargement de l'APK", details: String(error) },
      { status: 500 }
    );
  }
}
