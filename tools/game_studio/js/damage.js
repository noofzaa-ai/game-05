// JS MIRROR of logic/build/damage.gd (DAMAGE MODEL v2, Boss 2026-12-01). Read-only calculator for the Game Studio.
// Mirrors: pen_multiplier, crit_multiplier, bonus_multiplier, element_multiplier, _cap_a, the crit chance clamp in
// _compute (step 5), the flat step (7) and expected() (crit chance x crit total + rest x normal total, unrounded).
// Simplifications vs GDScript (the calculator has no skills/mods): one element portion per hit (split 100% to the chosen
// element), base = set ATK x power x (1 + increased) x more, no conversion/gain_as/stat_as, no ailments.
// If damage.gd changes, update this file; the constants come from data/build/rules.json (catalog.stats.rules).
(function (root) {
  "use strict";
  const num = (v, d) => (v === undefined || v === null || isNaN(+v) ? d : +v);

  // damage.gd _cap_a
  function capA(a, rules) {
    const cap = num(rules.a_cap, 8.0);
    return cap <= 0 ? a : Math.min(cap, a);
  }
  // damage.gd pen_multiplier: d = (PEN - DEF)/100; d < knee -> d + 1, else d x slope + offset; floor, cap
  function penMultiplier(pen, def, rules) {
    const d = (pen - def) / 100.0;
    const a = d < num(rules.pen_knee, 1.5) ? d + 1.0 : d * num(rules.pen_slope, 2.0) + num(rules.pen_offset, -0.5);
    return capA(Math.max(num(rules.pair_floor, 0.2), a), rules);
  }
  // damage.gd crit_multiplier: (crit_damage - crit_resist)/100, ignores DEF/MDEF; same floor and cap
  function critMultiplier(critDamage, critResist, rules) {
    return capA(Math.max(num(rules.pair_floor, 0.2), (critDamage - critResist) / 100.0), rules);
  }
  // damage.gd bonus_multiplier
  function bonusMultiplier(bonus, reduction, rules) {
    return Math.max(num(rules.pair_floor, 0.2), 1.0 + (bonus - reduction) / 100.0);
  }
  // damage.gd element_multiplier: eff = max(res - pen, min(res, 0)); neutral = 1
  // Pair C (Boss 2026-12-09: ONE element stat, no element pen): element damage vs element resist; a neutral hit has no
  // element damage of its own (attunement in damage.gd lends it the attacker's strongest element; here: pick the element).
  function elementMultiplier(type, elBonus, resist, rules) {
    const bonus = type === "neutral" ? 0.0 : elBonus;
    return Math.max(num(rules.pair_floor, 0.2), 1.0 + (bonus - resist) / 100.0);
  }

  // One hit, both crit outcomes. In = plain numbers (see calc form). crit_damage is ON TOP of rules.base_crit_damage,
  // crit_rate on top of rules.base_crit_rate, exactly as attack_stats() / _compute() do.
  function compute(i, rules) {
    const atk = num(i.atk, 0);
    const base = atk * num(i.power, 1) * (1 + num(i.increased, 0) / 100) * (1 + num(i.more, 0) / 100);
    let chance = num(rules.base_crit_rate, 5) + num(i.crit_rate, 0) - num(i.crit_guard, 0);
    chance = Math.min(Math.max(chance, 0), num(rules.crit_rate_max, 100));
    if (i.cannot_crit) chance = 0;
    const critDamage = num(i.crit_damage, 0) + num(rules.base_crit_damage, 150);
    const aN = penMultiplier(num(i.pen, 0), num(i.def, 0), rules);
    const aC = critMultiplier(critDamage, num(i.crit_resist, 0), rules);
    const b = bonusMultiplier(num(i.damage_bonus, 0), num(i.damage_reduction, 0), rules);
    const immune = !!i.immune && i.element !== "neutral";
    const c = immune ? 0 : elementMultiplier(i.element || "neutral", num(i.element_bonus, 0), num(i.element_resist, 0), rules);
    const flat = Math.max(0, num(i.flat_damage, 0) - num(i.flat_reduction, 0));
    const flatPart = flat > 0 && base > 0 ? flat * b * c : 0; // step 7: x B x C, never x A
    const normalRaw = base * aN * b * c + flatPart;
    const critRaw = base * aC * b * c + flatPart;
    const round = (raw) => {
      let t = Math.round(raw); // GDScript roundf rounds half away from zero; equal for positive values
      if (raw > 0) t = Math.max(num(rules.min_damage, 1), t);
      return t;
    };
    const p = chance / 100;
    return {
      base, chance, critDamage, aN, aC, b, c, flatPart,
      normal: round(normalRaw), crit: round(critRaw), normalRaw, critRaw,
      expected: p * critRaw + (1 - p) * normalRaw,
      d: (num(i.pen, 0) - num(i.def, 0)) / 100,
    };
  }

  root.ZorxDamage = { penMultiplier, critMultiplier, bonusMultiplier, elementMultiplier, compute };
})(window);
