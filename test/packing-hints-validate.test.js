import { describe, it, expect } from 'vitest';
import { createRequire } from 'module';

// lib/packing-items.js and packing-icons.js are browser <script> files with a
// CommonJS guard appended, so they're required rather than imported.
const require_ = createRequire(import.meta.url);
const { validateHints, AI_CATEGORY, MAX_ADDED, MAX_QTY_HINTS } =
  require_('../api/_packing-hints-validate.js');

// A realistic slice of what the engine would have suggested.
const SUGGESTED = [
  'Essentials::Passport',
  'Clothing::T-Shirts',
  'Clothing::Socks',
  'Clothing::Underwear',
];

describe('validateHints — hostile model output', () => {
  it('drops a quantity for an item the engine never suggested', () => {
    // Otherwise the model could smuggle an arbitrary key into a payload that
    // every member of the trip reads.
    const r = validateHints({ qty: { 'Beach::Snorkel Set': { qty: 2 } } }, SUGGESTED);
    expect(r.qty).toEqual({});
    expect(r.dropped).toContain('qty:Beach::Snorkel Set:not-suggested');
  });

  it('drops out-of-range, non-integer and negative quantities', () => {
    const r = validateHints({
      qty: {
        'Clothing::T-Shirts': { qty: 9999 },
        'Clothing::Socks':    { qty: -1 },
        'Clothing::Underwear':{ qty: 3.5 },
      },
    }, SUGGESTED);
    expect(r.qty).toEqual({});
    expect(r.dropped).toHaveLength(3);
  });

  it('accepts the boundary values 1 and 99', () => {
    const r = validateHints({
      qty: { 'Clothing::T-Shirts': { qty: 1 }, 'Clothing::Socks': { qty: 99 } },
    }, SUGGESTED);
    expect(r.qty['Clothing::T-Shirts'].qty).toBe(1);
    expect(r.qty['Clothing::Socks'].qty).toBe(99);
  });

  it('strips markup from the reason text', () => {
    const r = validateHints({
      qty: { 'Clothing::T-Shirts': { qty: 6, why: '<script>alert(1)</script>' } },
    }, SUGGESTED);
    const why = r.qty['Clothing::T-Shirts'].why;
    expect(why).not.toMatch(/[<>'"`;]/);
    expect(why).toBe('scriptalert(1)/script');
  });

  it('caps the number of quantity hints', () => {
    const many = {};
    for (let i = 0; i < 200; i++) many[`fake::item${i}`] = { qty: 2 };
    // All are unsuggested here, so also confirms nothing leaks through volume.
    const r = validateHints({ qty: many }, SUGGESTED);
    expect(Object.keys(r.qty)).toHaveLength(0);
  });

  it('caps added items at MAX_ADDED', () => {
    const added = Array.from({ length: 20 }, (_, i) => ({
      name: `Gadget ${i}`, icon: 'travel_adapter', qty: 1,
    }));
    const r = validateHints({ added }, SUGGESTED);
    expect(r.added).toHaveLength(MAX_ADDED);
    expect(r.dropped).toContain('added:over-limit');
  });

  it('rejects an added item whose name collides with the catalogue', () => {
    // The list dedupes by name, so a duplicate would shadow the real item.
    const r = validateHints({
      added: [{ name: 'T-Shirts', icon: 'tshirt', qty: 3 }],
    }, SUGGESTED);
    expect(r.added).toHaveLength(0);
    expect(r.dropped.some(d => d.includes('duplicates-catalogue'))).toBe(true);
  });

  it('is case-insensitive about catalogue collisions', () => {
    const r = validateHints({
      added: [{ name: 'pAsSpOrT', icon: 'passport', qty: 1 }],
    }, SUGGESTED);
    expect(r.added).toHaveLength(0);
  });

  it('rejects an unknown icon rather than rendering a broken slot', () => {
    const r = validateHints({
      added: [{ name: 'Moon Boots', icon: 'definitely_not_an_icon', qty: 1 }],
    }, SUGGESTED);
    expect(r.added).toHaveLength(0);
    expect(r.dropped.some(d => d.includes('bad-icon'))).toBe(true);
  });

  it('rejects an empty or whitespace-only added name', () => {
    const r = validateHints({
      added: [{ name: '   ', icon: 'travel_adapter' }, { name: '', icon: 'travel_adapter' }],
    }, SUGGESTED);
    expect(r.added).toHaveLength(0);
  });

  it('drops a duplicate added item without dropping the first', () => {
    const r = validateHints({
      added: [
        { name: 'Type-F Adapter', icon: 'travel_adapter', qty: 1 },
        { name: 'type-f adapter', icon: 'travel_adapter', qty: 1 },
      ],
    }, SUGGESTED);
    expect(r.added).toHaveLength(1);
  });

  it('survives garbage shapes without throwing', () => {
    for (const bad of [null, undefined, 42, 'nope', [], { qty: 'no' }, { added: 'no' },
                       { qty: null, added: null }, { added: [null, 7, 'x'] }]) {
      expect(() => validateHints(bad, SUGGESTED)).not.toThrow();
    }
    expect(validateHints(null, SUGGESTED).qty).toEqual({});
  });

  it('never returns an added item outside the AI category', () => {
    const r = validateHints({
      added: [{ name: 'Type-F Adapter', icon: 'travel_adapter', qty: 1 }],
    }, SUGGESTED);
    expect(r.added[0].key.startsWith(AI_CATEGORY + '::')).toBe(true);
  });
});

describe('validateHints — well-formed output', () => {
  it('keeps a valid quantity hint and a valid added item', () => {
    const r = validateHints({
      qty: { 'Clothing::T-Shirts': { qty: 6, why: 'Humid — you will change daily' } },
      added: [{ name: 'Type-F Adapter', icon: 'travel_adapter', qty: 1, shared: true,
                why: 'Portugal uses Type-F sockets' }],
    }, SUGGESTED);

    expect(r.qty['Clothing::T-Shirts']).toEqual({ qty: 6, why: 'Humid — you will change daily' });
    expect(r.added[0]).toMatchObject({
      name: 'Type-F Adapter', icon: 'travel_adapter', qty: 1, shared: true,
    });
    expect(r.dropped).toHaveLength(0);
  });

  it('defaults a missing/invalid added qty to 1 rather than dropping the item', () => {
    const r = validateHints({
      added: [{ name: 'Temple Shawl', icon: 'scarf' }],
    }, SUGGESTED);
    expect(r.added[0].qty).toBe(1);
  });

  it('defaults shared to false unless explicitly true', () => {
    const r = validateHints({
      added: [{ name: 'Temple Shawl', icon: 'scarf', shared: 'yes' }],
    }, SUGGESTED);
    expect(r.added[0].shared).toBe(false);
  });

  it('keeps good entries alongside bad ones instead of failing the whole response', () => {
    const r = validateHints({
      qty: {
        'Clothing::T-Shirts': { qty: 6 },     // good
        'Clothing::Socks':    { qty: 0 },     // bad
        'Nope::Nothing':      { qty: 2 },     // bad
      },
      added: [
        { name: 'Type-F Adapter', icon: 'travel_adapter' },   // good
        { name: 'Socks', icon: 'socks' },                     // bad: collides
      ],
    }, SUGGESTED);
    expect(Object.keys(r.qty)).toEqual(['Clothing::T-Shirts']);
    expect(r.added.map(a => a.name)).toEqual(['Type-F Adapter']);
    expect(r.dropped).toHaveLength(3);
  });
});
