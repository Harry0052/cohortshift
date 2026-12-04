import { useEffect, useMemo, useReducer, useState } from 'react';
import { Results } from './Results';
import { type DemoData, type Selection, buildView, initialSelection, measureOf } from './model';

type Action = Partial<Selection>;
const reducer = (state: Selection, action: Action): Selection => ({ ...state, ...action });

// Browsers can block storage (strict privacy settings, sandboxed frames). The page must still render.
function readStoredTheme(): string | null {
  try {
    return localStorage.getItem('theme');
  } catch {
    return null;
  }
}

function storeTheme(theme: string): void {
  try {
    localStorage.setItem('theme', theme);
  } catch {
    // Not saved; the choice still applies to this visit.
  }
}

function useTheme(): [boolean, () => void] {
  const [dark, setDark] = useState<boolean>(() => {
    const stored = readStoredTheme();
    if (stored) return stored === 'dark';
    return window.matchMedia('(prefers-color-scheme: dark)').matches;
  });
  useEffect(() => {
    document.documentElement.dataset.theme = dark ? 'dark' : 'light';
  }, [dark]);
  return [dark, () => {
    storeTheme(dark ? 'light' : 'dark');
    setDark(!dark);
  }];
}

export function Dashboard({ data }: { data: DemoData }) {
  const [sel, dispatch] = useReducer(reducer, initialSelection);
  const view = useMemo(() => buildView(data, sel), [data, sel]);
  const measure = measureOf(data, sel.measure);
  const steps = data.custom_steps;
  return (
    <>
      <section className="card" aria-labelledby="scenario-h">
        <h2 id="scenario-h">Scenario</h2>
        <p className="sub">
          Pick a study and a target population, choose whether joint tables are published, or substitute your own target mix.
          Every result below is computed by the CohortShift R engine from the NHANES counts.
        </p>
        <div className="controls">
          <div className="field" role="radiogroup" aria-label="Severity definition">
            Severity definition
            <div className="seg">
              {data.measures.map((m) => (
                <label key={m.key}>
                  <input type="radio" name="measure" value={m.key} checked={sel.measure === m.key} onChange={() => dispatch({ measure: m.key })} />
                  {m.label}
                </label>
              ))}
            </div>
          </div>
          <label>
            Study (examined participants)
            <select value={sel.study} onChange={(e) => dispatch({ study: e.target.value })}>
              {data.populations.map((p) => (
                <option key={p.key} value={p.key}>{p.label}</option>
              ))}
            </select>
          </label>
          <label>
            Target population (survey-weighted)
            <select value={sel.target} onChange={(e) => dispatch({ target: e.target.value })}>
              {data.populations.map((p) => (
                <option key={p.key} value={p.key}>{p.label}</option>
              ))}
              <option value="custom">Custom target mix…</option>
            </select>
          </label>
          <div className="field" role="radiogroup" aria-label="Joint tables">
            Joint tables
            <div className="seg">
              <label>
                <input type="radio" name="joints" checked={!sel.joints} onChange={() => dispatch({ joints: false })} />
                Withheld
              </label>
              <label>
                <input type="radio" name="joints" checked={sel.joints} onChange={() => dispatch({ joints: true })} />
                Published
              </label>
            </div>
          </div>
        </div>
        {sel.target === 'custom' && (
          <div className="controls" data-testid="custom-controls">
            <label>
              Target share aged 65+: <strong>{sel.customAge}%</strong>
              <input type="range" min={steps[0]} max={steps[steps.length - 1]} step={steps[1]! - steps[0]!} value={sel.customAge} onChange={(e) => dispatch({ customAge: Number(e.target.value) })} />
            </label>
            <label>
              Target share with {measure.label.toLowerCase()}: <strong>{sel.customSevere}%</strong>
              <input type="range" min={steps[0]} max={steps[steps.length - 1]} step={steps[1]! - steps[0]!} value={sel.customSevere} onChange={(e) => dispatch({ customSevere: Number(e.target.value) })} />
            </label>
          </div>
        )}
        <p className="muted">
          {measure.label}: {measure.rule}. The study side is the unweighted NHANES sample standing in for a study cohort; the target side is the weighted U.S. population it represents.
        </p>
      </section>
      <Results data={data} sel={sel} view={view} />
    </>
  );
}

type Stamp = { commit: string; builtAt: string };

export function App() {
  const [data, setData] = useState<DemoData | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [stamp, setStamp] = useState<Stamp | null>(null);
  const [dark, toggle] = useTheme();
  useEffect(() => {
    fetch('./data/cohortshift.json')
      .then((r) => (r.ok ? (r.json() as Promise<DemoData>) : Promise.reject(new Error(`HTTP ${r.status}`))))
      .then(setData)
      .catch((e: unknown) => setError(`Could not load the precomputed results (${String(e)}).`));
    fetch('./version.json')
      .then((r) => (r.ok ? (r.json() as Promise<Stamp>) : null))
      .then((s) => s && setStamp(s))
      .catch(() => undefined);
  }, []);
  const repo = 'https://github.com/Harry0052/cohortshift';
  return (
    <>
      <a className="skip" href="#app">Skip to the demo</a>
      <header className="site-header wrap">
        <div className="top">
          <h1>CohortShift</h1>
          <nav aria-label="Project links">
            <a href={repo}>Source on GitHub</a>
            <a href={`${repo}#readme`}>Docs</a>
            <button type="button" onClick={toggle}>
              {dark ? 'Light theme' : 'Dark theme'}
            </button>
          </nav>
        </div>
        <p className="pitch">
          Compare a study with its target population and see which subgroup gaps are observed, which are only bounded by the margins, and which aggregate data cannot resolve.
        </p>
      </header>
      <main className="wrap" id="app" tabIndex={-1}>
        {error && <p className="callout" role="alert">{error}</p>}
        {!data && !error && <p className="muted" role="status">Loading the precomputed engine results…</p>}
        {data && <Dashboard data={data} />}
      </main>
      <footer className="site-footer wrap">
        <p>
          Data: <a href="https://www.cdc.gov/nchs/nhanes/index.html">NHANES 2009 to 2012, NCHS/CDC</a> (License: U.S. government public domain), via the{' '}
          <a href="https://github.com/ProjectMOSAIC/NHANES">NHANES R package</a> (License: GPL ≥ 2). Aggregate counts only.
        </p>
        <p>
          <a href={repo}>Harry0052/cohortshift</a> ·{' '}
          {stamp ? (
            <>
              commit <a className="mono" href={`${repo}/commit/${stamp.commit}`}>{stamp.commit.slice(0, 7)}</a> · built {stamp.builtAt.slice(0, 16).replace('T', ' ')} UTC
            </>
          ) : (
            'development build'
          )}
        </p>
        <p>Research software, not medical advice. Gaps describe cohort composition, not treatment effects, and make no claim that any result generalizes.</p>
      </footer>
    </>
  );
}
