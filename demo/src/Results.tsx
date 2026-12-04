import { type DemoData, type Selection, type View, analysisText, assumptionsCsv, measureOf, pp } from './model';

const EVIDENCE: Record<string, { text: string; cls: string; icon: string }> = {
  identified: { text: 'Observed, exact joint', cls: 'good', icon: '✓' },
  bounded: { text: 'Bounded, not observed', cls: 'warn', icon: '!' },
};

function RangeChart({ view }: { view: View }) {
  const W = 640;
  const rowH = 44;
  const left = 190;
  const right = 24;
  const H = 40 + view.cells.length * rowH;
  const all = view.cells.flatMap((c) => [c.low, c.high, 0]);
  const lo = Math.min(...all);
  const hi = Math.max(...all);
  const pad = Math.max(2, (hi - lo) * 0.08);
  const min = Math.floor((lo - pad) / 5) * 5;
  const max = Math.ceil((hi + pad) / 5) * 5;
  const x = (v: number): number => left + ((v - min) / (max - min)) * (W - left - right);
  const ticks: number[] = [];
  const step = max - min > 60 ? 20 : 10;
  for (let t = Math.ceil(min / step) * step; t <= max; t += step) ticks.push(t);
  return (
    <svg viewBox={`0 0 ${W} ${H}`} role="img" aria-labelledby="chart-title chart-desc" style={{ height: 'auto' }}>
      <title id="chart-title">Study minus target gap by age and severity intersection, percentage points</title>
      <desc id="chart-desc">
        {view.cells
          .map((c) => `${c.label}: ${c.evidence === 'identified' ? pp(c.low) : `${pp(c.low)} to ${pp(c.high)}`}`)
          .join('. ')}
      </desc>
      {ticks.map((t) => (
        <g key={t}>
          <line x1={x(t)} x2={x(t)} y1={8} y2={H - 28} stroke="var(--grid)" strokeWidth={1} />
          <text x={x(t)} y={H - 10} textAnchor="middle" fontSize={12} fill="var(--text-2)">
            {t}
          </text>
        </g>
      ))}
      <line x1={x(0)} x2={x(0)} y1={8} y2={H - 28} stroke="var(--axis)" strokeWidth={1.5} />
      {view.cells.map((c, i) => {
        const y = 28 + i * rowH;
        return (
          <g key={c.label}>
            <text x={left - 10} y={y + 4} textAnchor="end" fontSize={13} fill="var(--text)">
              {c.label}
            </text>
            {c.evidence === 'identified' ? (
              <circle cx={x(c.low)} cy={y} r={6} fill="var(--series-1)" />
            ) : (
              <>
                <line x1={x(c.low)} x2={x(c.high)} y1={y} y2={y} stroke="var(--series-2)" strokeWidth={4} strokeLinecap="round" />
                <line x1={x(c.low)} x2={x(c.low)} y1={y - 7} y2={y + 7} stroke="var(--series-2)" strokeWidth={2} />
                <line x1={x(c.high)} x2={x(c.high)} y1={y - 7} y2={y + 7} stroke="var(--series-2)" strokeWidth={2} />
              </>
            )}
            <title>
              {c.label}: {c.evidence === 'identified' ? pp(c.low) : `${pp(c.low)} to ${pp(c.high)}`} percentage points
            </title>
          </g>
        );
      })}
      <text x={(left + W - right) / 2} y={H - 0} textAnchor="middle" fontSize={11} fill="var(--text-2)" />
    </svg>
  );
}

function download(name: string, text: string, type: string): void {
  const url = URL.createObjectURL(new Blob([text], { type }));
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  a.click();
  URL.revokeObjectURL(url);
}

export function Results({ data, sel, view }: { data: DemoData; sel: Selection; view: View }) {
  const measure = measureOf(data, sel.measure);
  const ageInf = view.inference?.find((r) => r.stratum === 'age_65_plus');
  const sevInf = view.inference?.find((r) => r.stratum === 'severe');
  const ci = (r?: { gap_pp_low: number; gap_pp_high: number }): string =>
    r ? `95% CI ${pp(r.gap_pp_low)} to ${pp(r.gap_pp_high)}` : 'interval not computed for a custom mix';
  const coveragePct = Math.round((100 * view.coverage.identified) / view.coverage.requested);
  return (
    <section className="card" aria-labelledby="results-h">
      <h2 id="results-h">Result</h2>
      <p className="sub">Study share minus target share, in percentage points (pp).</p>
      <div className="stats" role="group" aria-label="Headline results">
        <div className="stat">
          <div className="label">Age 65+ gap</div>
          <div className="value" data-testid="age-gap">{pp(view.ageGap)} pp</div>
          <div className="note">{ci(ageInf)}</div>
        </div>
        <div className="stat">
          <div className="label">{measure.label} gap</div>
          <div className="value" data-testid="severe-gap">{pp(view.severeGap)} pp</div>
          <div className="note">{ci(sevInf)}</div>
        </div>
        <div className="stat">
          <div className="label">Coverage</div>
          <div className="value" data-testid="coverage">
            {view.coverage.identified} of {view.coverage.requested}
          </div>
          <div className="note">requested subgroups with identified counts ({coveragePct}%)</div>
        </div>
      </div>

      <p className="callout" data-testid="analysis" aria-live="polite">
        {analysisText(data, sel, view)}
      </p>

      <h3>Intersections</h3>
      <div className="chart-box">
        <RangeChart view={view} />
      </div>
      <ul className="legend" aria-label="Chart legend">
        <li>
          <span className="swatch dot" style={{ background: 'var(--series-1)' }} aria-hidden="true" />
          Observed gap (exact joint)
        </li>
        <li>
          <span className="swatch bar" style={{ background: 'var(--series-2)' }} aria-hidden="true" />
          Possible range of the gap (bounded)
        </li>
      </ul>
      <div className="table-scroll">
        <table className="data">
          <caption className="sr-only">Age by severity intersections: evidence, counts and gap</caption>
          <thead>
            <tr>
              <th scope="col">Intersection</th>
              <th scope="col">Evidence</th>
              <th scope="col" className="num">Study count</th>
              <th scope="col" className="num">Target count</th>
              <th scope="col" className="num">Gap (pp)</th>
            </tr>
          </thead>
          <tbody>
            {view.cells.map((c) => {
              const ev = EVIDENCE[c.evidence]!;
              return (
                <tr key={c.label} data-evidence={c.evidence}>
                  <th scope="row">{c.label}</th>
                  <td>
                    <span className={`pill ${ev.cls}`}>
                      <span aria-hidden="true">{ev.icon}</span> {ev.text}
                    </span>
                  </td>
                  <td className="num">{c.studyText}</td>
                  <td className="num">{c.targetText}</td>
                  <td className="num">{c.evidence === 'identified' ? pp(c.low) : `${pp(c.low)} to ${pp(c.high)}`}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      <h3>Export</h3>
      <p className="sub">The assumptions and evidence behind this view, including source references.</p>
      <div className="controls">
        <button type="button" className="primary" onClick={() => download('cohortshift-assumptions.csv', assumptionsCsv(data, sel, view), 'text/csv')}>
          Download assumptions and evidence (CSV)
        </button>
        <button type="button" onClick={() => download('cohortshift-selection.json', `${JSON.stringify({ selection: sel, view }, null, 2)}\n`, 'application/json')}>
          Download as JSON
        </button>
      </div>
      <p className="muted">
        Study source <span className="mono">{view.studyTable}</span> · target source <span className="mono">{view.targetTable}</span>
      </p>
    </section>
  );
}
