'use client';

import { useState } from 'react';
import Link from 'next/link';
import { ArrowRight } from 'lucide-react';
import { formatFcfa } from './landing-data';

function getMonthlySubscription(count: number): number {
  if (count <= 5) return 5000;
  if (count <= 15) return 10000;
  return 15000;
}

export function RoiCalculator() {
  const [employeeCount, setEmployeeCount] = useState(25);

  const monthlyCost = getMonthlySubscription(employeeCount);
  const annualCost = monthlyCost * 12;
  const perEmployeeCost = Math.round(monthlyCost / employeeCount);
  const badgeuseYear1Cost = 550000;
  const year1Savings = badgeuseYear1Cost - annualCost;

  return (
    <section
      id="simulateur"
      className="py-20 bg-[#F4F7FD] relative"
    >
      <div className="max-w-4xl mx-auto px-4 sm:px-6 lg:px-8 space-y-10">
        <div className="text-center space-y-3">
          <span className="text-xs font-extrabold text-[#1D4ED8] uppercase tracking-widest">
            Faites le calcul pour votre effectif
          </span>
          <h2 className="text-3xl sm:text-4xl font-black text-slate-900 tracking-tight">
            Combien économisez-vous dès la première année ?
          </h2>
          <p className="text-sm sm:text-base text-slate-600 max-w-2xl mx-auto">
            À partir de 16 collaborateurs, le tarif reste bloqué à <strong className="text-slate-900">15 000 FCFA/mois pour toujours</strong> — que vous soyez 20, 50 ou 100.
          </p>
        </div>

        <div className="p-7 sm:p-10 rounded-3xl bg-white border-2 border-blue-200/80 shadow-xl shadow-blue-950/5 space-y-8">
          <div className="space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
              <label htmlFor="roi-employee-slider" className="text-sm font-bold text-slate-800">
                Nombre de collaborateurs dans votre entreprise :
              </label>
              <span className="text-2xl font-black text-[#1D4ED8] font-mono px-4 py-1.5 rounded-xl bg-blue-50 border border-blue-200 self-start sm:self-auto">
                {employeeCount} {employeeCount > 1 ? 'employés' : 'employé'}
              </span>
            </div>

            <input
              id="roi-employee-slider"
              type="range"
              min={1}
              max={100}
              value={employeeCount}
              onChange={(e) => setEmployeeCount(parseInt(e.target.value, 10))}
              className="w-full h-3 bg-slate-200 rounded-lg appearance-none cursor-pointer accent-[#1D4ED8]"
            />

            <div className="flex justify-between text-[11px] text-slate-500 font-mono font-semibold">
              <span>1</span>
              <span>15 (PME)</span>
              <span>50</span>
              <span>100+ salariés</span>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-5 pt-6 border-t border-slate-100 text-center">
            <div className="p-5 rounded-2xl bg-[#F4F7FD] border border-blue-100 space-y-1">
              <span className="text-xs font-semibold text-slate-600">Votre forfait Watillo</span>
              <p className="text-2xl font-black text-[#1D4ED8]">
                {formatFcfa(monthlyCost)} FCFA<span className="text-xs font-bold text-slate-500">/mois</span>
              </p>
              <span className="inline-block text-[11px] text-[#1D4ED8] font-extrabold">
                Soit {formatFcfa(perEmployeeCost)} FCFA / employé
              </span>
            </div>

            <div className="p-5 rounded-2xl bg-slate-50 border border-slate-200 space-y-1">
              <span className="text-xs font-semibold text-slate-600">1 Badgeuse murale (An 1)</span>
              <p className="text-2xl font-black text-rose-600 line-through">
                {formatFcfa(badgeuseYear1Cost)} FCFA
              </p>
              <span className="inline-block text-[11px] text-slate-500">
                Achat + pose + maintenance (1 seul site)
              </span>
            </div>

            <div className="p-5 rounded-2xl bg-emerald-50 border border-emerald-200 space-y-1">
              <span className="text-xs font-bold text-emerald-800">Économie nette (An 1)</span>
              <p className="text-2xl font-black text-emerald-700">
                +{formatFcfa(year1Savings)} FCFA
              </p>
              <span className="inline-block text-[11px] text-emerald-700 font-bold">
                Hors retards stoppés dès le mois 1
              </span>
            </div>
          </div>

          <div className="pt-1 text-center space-y-2">
            <Link
              href={`/register?plan=${employeeCount <= 5 ? 'starter' : employeeCount <= 15 ? 'croissance' : 'illimite'}`}
              className="inline-flex items-center justify-center gap-2.5 px-8 py-4 rounded-2xl bg-gradient-to-r from-[#1D4ED8] to-[#2563EB] hover:from-blue-700 hover:to-blue-600 text-white font-black text-xs sm:text-sm shadow-xl shadow-blue-600/25 transition active:scale-95"
            >
              <span>Économiser {formatFcfa(year1Savings)} FCFA avec {employeeCount} employés</span>
              <ArrowRight className="w-4 h-4" />
            </Link>
            <p className="text-[11px] text-slate-500 font-medium">
              14 jours d’essai gratuit complet • Sans carte bancaire • Déployé en 5 minutes
            </p>
          </div>
        </div>
      </div>
    </section>
  );
}
