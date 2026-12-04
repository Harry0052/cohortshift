import { render, screen, within } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { Results } from './Results';
import { type DemoData, type Selection, buildView } from './model';

const cell = (age: string, severity: string, evidence: 'identified' | 'bounded') => ({
  age,
  severity,
  evidence,
  count_status: 'x',
  study: evidence === 'identified' ? { count: 3, low: 3, high: 3 } : { count: null, low: 0, high: 3 },
  target: evidence === 'identified' ? { count: 5, low: 5, high: 5 } : { count: null, low: 0, high: 5 },
  gap: evidence === 'identified' ? -2 : null,
  gap_low: evidence === 'identified' ? -2 : -10,
  gap_high: evidence === 'identified' ? -2 : 10,
});
// Structure-only fixture for the component; the real numbers are asserted in the e2e tests.
const data = {
  source: { name: 'n', url: 'u', raw_sha256: 'h', raw_license: 'l', study_counts: 's', target_counts: 't' },
  measures: [{ key: 'm', label: 'Severe thing', definition_id: 'd', rule: 'r' }],
  populations: [{ key: 'a', label: 'Group A' }],
  custom: {},
  custom_steps: [0, 10],
  results: {
    'm|a|a|0': {
      marginals: [
        { variable: 'age', stratum: 'age_65_plus', study_count: 3, study_n: 10, target_count: 5, target_n: 10, gap: -20 },
        { variable: 'severity', stratum: 'severe', study_count: 3, study_n: 10, target_count: 5, target_n: 10, gap: -20 },
      ],
      cells: [cell('age_65_plus', 'severe', 'bounded'), cell('age_65_plus', 'not_severe', 'identified'), cell('under_65', 'severe', 'bounded'), cell('under_65', 'not_severe', 'bounded')],
      coverage: { requested: 8, identified: 5, share: 0.625 },
      provenance: { study: 'study-ref', target: 'target-ref', scenario: null },
      inference: [],
    },
  },
} as unknown as DemoData;
const sel: Selection = { measure: 'm', study: 'a', target: 'a', joints: false, customAge: 0, customSevere: 0 };

describe('Results', () => {
  it('labels each intersection by evidence and shows coverage', () => {
    render(<Results data={data} sel={sel} view={buildView(data, sel)} />);
    expect(screen.getByTestId('coverage')).toHaveTextContent('5 of 8');
    expect(screen.getByTestId('age-gap')).toHaveTextContent('−20.0 pp');
    const table = screen.getByRole('table');
    expect(within(table).getAllByText(/Bounded, not observed/)).toHaveLength(3);
    expect(within(table).getAllByText(/Observed, exact joint/)).toHaveLength(1);
  });
  it('offers the export as a keyboard-reachable button', () => {
    render(<Results data={data} sel={sel} view={buildView(data, sel)} />);
    expect(screen.getByRole('button', { name: /Download assumptions and evidence/ })).toBeEnabled();
  });
});
