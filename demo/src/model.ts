// Types and pure view-model code for the demo. Every number shown comes from
// cohortshift.json, which scripts/build_demo_data.R produces with the R engine.
// Nothing here recomputes a bound or a gap.

export type Evidence = 'identified' | 'bounded';
export type Side = { count: number | null; low: number | null; high: number | null };
export type Cell = {
  age: string;
  severity: string;
  evidence: Evidence;
  count_status: string;
  study: Side;
  target: Side;
  gap: number | null;
  gap_low: number | null;
  gap_high: number | null;
};
export type Marginal = {
  variable: string;
  stratum: string;
  study_count: number;
  study_n: number;
  target_count: number;
  target_n: number;
  gap: number;
};
export type Inference = {
  variable: string;
  stratum: string;
  study_share: number;
  target_share: number;
  gap_pp: number;
  gap_pp_low: number;
  gap_pp_high: number;
  cohens_h: number;
  p_value: number;
};
export type Result = {
  marginals: Marginal[];
  cells: Cell[];
  coverage: { requested: number; identified: number; share: number };
  provenance: { study: string; target: string; scenario: string | null };
  inference: Inference[];
};
export type CustomPoint = { age_gap: number; sev_gap: number; cells: (string | number | null)[][] };
export type Measure = { key: string; label: string; definition_id: string; rule: string };
export type Population = { key: string; label: string };
export type DemoData = {
  source: { name: string; url: string; raw_sha256: string; raw_license: string; study_counts: string; target_counts: string };
  measures: Measure[];
  populations: Population[];
  results: Record<string, Result>;
  custom: Record<string, Record<string, CustomPoint>>;
  custom_steps: number[];
};

export type Selection = {
  measure: string;
  study: string;
  target: string; // a population key or 'custom'
  joints: boolean;
  customAge: number; // percent of the target aged 65+
  customSevere: number; // percent of the target with the severe stratum
};

export const initialSelection: Selection = {
  measure: 'hypertension2',
  study: 'white',
  target: 'all',
  joints: false,
  customAge: 30,
  customSevere: 20,
};

export type ViewCell = {
  label: string;
  evidence: Evidence;
  studyText: string;
  targetText: string;
  low: number;
  high: number;
  exact: number | null;
};
export type View = {
  coverage: { requested: number; identified: number };
  ageGap: number;
  severeGap: number;
  inference: Inference[] | null;
  cells: ViewCell[];
  studyTable: string;
  targetTable: string;
  customShares: boolean;
};

const int = (n: number): string => Math.round(n).toLocaleString('en-US');
export const pp = (v: number): string => `${v > 0 ? '+' : v < 0 ? '−' : ''}${Math.abs(v).toFixed(1)}`;
const range = (low: number | null, high: number | null): string =>
  low === null || high === null ? 'not available' : low === high ? int(low) : `${int(low)} to ${int(high)}`;
const sideText = (s: Side): string => (s.count !== null ? int(s.count) : range(s.low, s.high));

export const measureOf = (data: DemoData, key: string): Measure => {
  const found = data.measures.find((m) => m.key === key);
  if (!found) throw new Error(`unknown measure ${key}`);
  return found;
};
export const populationLabel = (data: DemoData, key: string): string =>
  key === 'custom' ? 'Custom target mix' : (data.populations.find((p) => p.key === key)?.label ?? key);

export const cellLabel = (cell: { age: string; severity: string }, measure: Measure): string =>
  `${cell.age === 'age_65_plus' ? 'Age 65+' : 'Age 18 to 64'} and ${
    cell.severity === 'severe' ? measure.label.toLowerCase() : `not ${measure.label.toLowerCase()}`
  }`;

export function buildView(data: DemoData, sel: Selection): View {
  const measure = measureOf(data, sel.measure);
  const j = sel.joints ? 1 : 0;
  const baseline = data.results[`${sel.measure}|${sel.study}|${sel.target === 'custom' ? 'all' : sel.target}|${j}`];
  if (!baseline) throw new Error('no precomputed result for this selection');
  const ageOf = (r: Result): number => r.marginals.find((m) => m.stratum === 'age_65_plus')!.gap;
  const sevOf = (r: Result): number => r.marginals.find((m) => m.stratum === 'severe')!.gap;
  if (sel.target !== 'custom') {
    return {
      coverage: baseline.coverage,
      ageGap: ageOf(baseline),
      severeGap: sevOf(baseline),
      inference: baseline.inference,
      cells: baseline.cells.map((c) => ({
        label: cellLabel(c, measure),
        evidence: c.evidence,
        studyText: sideText(c.study),
        targetText: sideText(c.target),
        low: c.gap_low ?? c.gap ?? 0,
        high: c.gap_high ?? c.gap ?? 0,
        exact: c.gap,
      })),
      studyTable: baseline.provenance.study,
      targetTable: baseline.provenance.target,
      customShares: false,
    };
  }
  const point = data.custom[`${sel.measure}|${sel.study}|${j}`]?.[`${sel.customAge}|${sel.customSevere}`];
  if (!point) throw new Error('no precomputed result for this custom mix');
  const order = [
    ['age_65_plus', 'severe'],
    ['age_65_plus', 'not_severe'],
    ['under_65', 'severe'],
    ['under_65', 'not_severe'],
  ] as const;
  const cells = order.map(([age, severity], i) => {
    const raw = point.cells[i]!;
    const evidence: Evidence = raw[0] === 'i' ? 'identified' : 'bounded';
    const study = baseline.cells.find((c) => c.age === age && c.severity === severity)!.study;
    const low = Number(raw[1]);
    const high = Number(raw[2]);
    const share =
      (age === 'age_65_plus' ? sel.customAge : 100 - sel.customAge) / 100;
    const sevShare = (severity === 'severe' ? sel.customSevere : 100 - sel.customSevere) / 100;
    return {
      label: cellLabel({ age, severity }, measure),
      evidence,
      studyText: sideText(study),
      targetText: `shares ${Math.round(share * 100)}% and ${Math.round(sevShare * 100)}%, joint not declared`,
      low,
      high,
      exact: raw[3] === null || raw[3] === undefined ? null : Number(raw[3]),
    } satisfies ViewCell;
  });
  return {
    coverage: {
      requested: 8,
      identified: 4 + cells.filter((c) => c.evidence === 'identified').length,
    },
    ageGap: point.age_gap,
    severeGap: point.sev_gap,
    inference: null,
    cells,
    studyTable: baseline.provenance.study,
    targetTable: `scenario:custom-mix:age65=${sel.customAge}%,severe=${sel.customSevere}%`,
    customShares: true,
  };
}

export function assumptionsCsv(data: DemoData, sel: Selection, view: View): string {
  const measure = measureOf(data, sel.measure);
  const lines = [
    ['section', 'item', 'value'],
    ['assumption', 'measure', `${measure.label} (${measure.definition_id}): ${measure.rule}`],
    ['assumption', 'study', `${populationLabel(data, sel.study)}: ${data.source.study_counts}`],
    ['assumption', 'target', `${populationLabel(data, sel.target)}: ${data.source.target_counts}`],
    ['assumption', 'joint tables', sel.joints ? 'published and used' : 'withheld; intersections bounded from the margins'],
    ['assumption', 'inference', 'study counts treated as a simple random sample; target shares treated as known'],
    ['provenance', 'study source', view.studyTable],
    ['provenance', 'target source', view.targetTable],
    ['provenance', 'raw file sha256', data.source.raw_sha256],
    ['coverage', 'subgroups with identified counts', `${view.coverage.identified} of ${view.coverage.requested}`],
    ['marginal gap pp', 'age 65+', view.ageGap.toFixed(3)],
    ['marginal gap pp', 'severe', view.severeGap.toFixed(3)],
    ...view.cells.map((c) => [
      'intersection',
      c.label,
      `${c.evidence}; study ${c.studyText}; target ${c.targetText}; gap pp ${c.low.toFixed(3)} to ${c.high.toFixed(3)}`,
    ]),
    ['note', 'scope', 'Composition only. Not a treatment effect, not medical advice.'],
  ];
  return `${lines.map((row) => row.map((v) => `"${String(v).replace(/"/g, '""')}"`).join(',')).join('\n')}\n`;
}

export function analysisText(data: DemoData, sel: Selection, view: View): string {
  const measure = measureOf(data, sel.measure);
  const study = populationLabel(data, sel.study);
  const target = populationLabel(data, sel.target);
  const exact = view.cells.filter((c) => c.evidence === 'identified').length;
  const widest = [...view.cells].sort((a, b) => b.high - b.low - (a.high - a.low))[0]!;
  const dir = (v: number): string => `${Math.abs(v).toFixed(1)} points ${v >= 0 ? 'higher' : 'lower'}`;
  const part1 = `Compared with ${target.toLowerCase()}, the ${study.toLowerCase()} in this study have a 65+ share ${dir(view.ageGap)} and a ${measure.label.toLowerCase()} share ${dir(view.severeGap)}.`;
  const part2 =
    exact === 0
      ? `No joint table is used, so all four age-by-severity cells are only bounded; the widest, ${widest.label.toLowerCase()}, spans ${pp(widest.low)} to ${pp(widest.high)} points.`
      : `${exact} of 4 intersections are observed; the rest stay bounded.`;
  return `${part1} ${part2} Matching margins would not prove matching intersections.`;
}
