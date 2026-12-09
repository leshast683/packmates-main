import { describe, it, expect } from 'vitest';
import { createRequire } from 'module';

const require_ = createRequire(import.meta.url);
const { validateHints, MIN_MAYBE, MAX_MAYBE } =
  require_('../api/_packing-hints-validate.js');

/* The "Just in case" shelf is supposed to be earned by the trip — every
   item there because of the destination, the forecast or an activity. The
   prompt asks for that; this file tests the half that enforces it, because
   asking is not enforcing. Hand warmers for Barcelona in August is how the
   gap got reported in the first place. */

const SUGGESTED = ['Essentials::Passport', 'Clothing::T-Shirts'];

/* Every flag api/packing-hints.js puts in shelfContext, all false. Tests
   switch on only what they're about, so a rule reading a flag nobody set
   fails loudly here rather than silently rejecting on every real trip. */
const NO_TRIP = {
  freezing: false, cold: false, hot: false, rainy: false, snowy: false,
  beach: false, swimming: false, hiking: false, camping: false, ski: false,
  gym: false, business: false, dining: false, nightOut: false, cruise: false,
  themePark: false, roadTrip: false, citySightseeing: false, train: false,
  days: 3,
};
const trip = (over) => ({ ...NO_TRIP, ...over });

const shelf = (...items) => ({ qty: {}, added: [], maybe: items });
const item = (name, icon) => ({ name, icon, qty: 1, why: 'because' });
const names = (res) => res.maybe.map(m => m.name);

describe('shelf conditions', () => {
  it('keeps sub-zero gear off a hot beach trip', () => {
    const res = validateHints(
      shelf(item('Hand Warmers', 'hand_warmers'),
            item('Thermal Socks', 'thermal_socks'),
            item('Fleece Sweater', 'fleece_sweater')),
      SUGGESTED, trip({ hot: true, beach: true }),
    );
    expect(names(res)).toEqual([]);
    expect(res.dropped.filter(d => d.includes('condition-not-met'))).toHaveLength(3);
  });

  it('allows sub-zero gear when the forecast low is below zero', () => {
    const res = validateHints(
      shelf(item('Hand Warmers', 'hand_warmers'), item('Thermal Socks', 'thermal_socks')),
      SUGGESTED, trip({ cold: true, freezing: true }),
    );
    expect(names(res)).toEqual(['Hand Warmers', 'Thermal Socks']);
  });

  it('separates merely-cold from freezing', () => {
    // Fleece is for chilly; hand warmers are not. This distinction is the
    // whole reason `cold` and `freezing` are separate flags.
    const res = validateHints(
      shelf(item('Fleece Vest', 'fleece_vest'), item('Hand Warmers', 'hand_warmers')),
      SUGGESTED, trip({ cold: true }),
    );
    expect(names(res)).toEqual(['Fleece Vest']);
  });

  it('drops the tripod and drone on a trip with nothing to photograph', () => {
    // These used to be unconditional — "the shelf's fixed pair". They now
    // have to be earned like everything else.
    const res = validateHints(
      shelf(item('Tripod', 'tripod'), item('Drone', 'drone')),
      SUGGESTED, trip({ business: true }),
    );
    expect(names(res)).toEqual([]);
  });

  it('keeps the tripod for sightseeing and the drone for open scenery', () => {
    const city = validateHints(
      shelf(item('Tripod', 'tripod'), item('Drone', 'drone')),
      SUGGESTED, trip({ citySightseeing: true }),
    );
    expect(names(city)).toEqual(['Tripod']);

    const hike = validateHints(
      shelf(item('Tripod', 'tripod'), item('Drone', 'drone')),
      SUGGESTED, trip({ hiking: true }),
    );
    expect(names(hike)).toEqual(['Tripod', 'Drone']);
  });

  it('matches espadrilles to the weather, not the calendar', () => {
    expect(names(validateHints(shelf(item('Espadrilles', 'espadrilles')),
      SUGGESTED, trip({ hot: true })))).toEqual(['Espadrilles']);
    expect(names(validateHints(shelf(item('Espadrilles', 'espadrilles')),
      SUGGESTED, trip({ cold: true })))).toEqual([]);
  });

  it('requires gaiters to have both a hike and bad weather', () => {
    expect(names(validateHints(shelf(item('Gaiters', 'gaiters')),
      SUGGESTED, trip({ hiking: true })))).toEqual([]);
    expect(names(validateHints(shelf(item('Gaiters', 'gaiters')),
      SUGGESTED, trip({ hiking: true, rainy: true })))).toEqual(['Gaiters']);
  });

  it('gates the laundry bag on trip length', () => {
    expect(names(validateHints(shelf(item('Laundry Bag', 'laundry_bag')),
      SUGGESTED, trip({ days: 4 })))).toEqual([]);
    expect(names(validateHints(shelf(item('Laundry Bag', 'laundry_bag')),
      SUGGESTED, trip({ days: 12 })))).toEqual(['Laundry Bag']);
  });

  it('matches a pool item by name even when the icon is wrong', () => {
    // The model picks both fields; a rule keyed only on `icon` would be
    // bypassed by sending the right name with a different icon.
    const res = validateHints(
      shelf({ name: 'Hand Warmers', icon: 'backpack', qty: 1, why: 'x' }),
      SUGGESTED, trip({ hot: true }),
    );
    expect(names(res)).toEqual([]);
  });

  it('lets an invented item through — no rule can be written for it', () => {
    // Category (d): things the pool doesn't contain. These are the model's
    // judgement call, and there is no way to pre-write a condition for
    // "door wedge for a hostel".
    const res = validateHints(
      shelf(item('Door Wedge', 'backpack'), item('Power Strip', 'charger')),
      SUGGESTED, trip({ citySightseeing: true }),
    );
    expect(names(res)).toEqual(['Door Wedge', 'Power Strip']);
  });

  it('backfills past rejected items instead of leaving holes', () => {
    /* The ordering bug this guards: capping at MAX_MAYBE and filtering
       afterwards meant each rejected item cost a slot, so a model that
       returned plenty still produced a short shelf. Here three pool items
       fail their conditions and the extras must close the gap. */
    const maybe = [
      item('Hand Warmers', 'hand_warmers'),   // rejected: not freezing
      item('Thermal Socks', 'thermal_socks'), // rejected: not freezing
      item('Drone', 'drone'),                 // rejected: nothing open to fly over
      ...Array.from({ length: MAX_MAYBE }, (_, i) => item(`Invented ${i}`, 'backpack')),
    ];
    const res = validateHints(shelf(...maybe), SUGGESTED, trip({ citySightseeing: true }));

    expect(res.maybe).toHaveLength(MAX_MAYBE);
    expect(res.maybe.length).toBeGreaterThanOrEqual(MIN_MAYBE);
    expect(names(res)).not.toContain('Hand Warmers');
    expect(names(res)).toContain('Invented 0');
  });

  it('still caps the shelf at MAX_MAYBE', () => {
    const maybe = Array.from({ length: MAX_MAYBE + 8 }, (_, i) => item(`Invented ${i}`, 'backpack'));
    const res = validateHints(shelf(...maybe), SUGGESTED, trip({ beach: true }));
    expect(res.maybe).toHaveLength(MAX_MAYBE);
  });

  it('applies no conditions when no trip context is supplied', () => {
    // Older callers pass nothing; they must keep working rather than
    // having every conditional item silently rejected.
    const res = validateHints(
      shelf(item('Hand Warmers', 'hand_warmers'), item('Drone', 'drone')),
      SUGGESTED, undefined,
    );
    expect(names(res)).toEqual(['Hand Warmers', 'Drone']);
  });
});
