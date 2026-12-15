/**
 * Marketing hub (jarvis-kit templates/marketing-hub): a small vitest-shaped layer on node:test, so the kit's tests
 * run the same everywhere: `node --test` in jarvis-kit, `npx tsx --test` (or as a plain script) in each app, whatever
 * test runner the app itself uses. Only what the tests need.
 */
import { describe, it } from "node:test";
import assert from "node:assert/strict";

export { describe, it };

type Fn = ((...a: unknown[]) => unknown) & { mock: { calls: unknown[][] } };
export const vi = {
  fn<T extends (...a: never[]) => unknown>(impl?: T): Fn {
    const calls: unknown[][] = [];
    const f = ((...a: unknown[]) => {
      calls.push(a);
      return impl ? (impl as unknown as (...x: unknown[]) => unknown)(...a) : undefined;
    }) as Fn;
    f.mock = { calls };
    return f;
  },
};

function partial(actual: unknown, expected: unknown): boolean {
  if (expected && typeof expected === "object" && !Array.isArray(expected)) {
    if (!actual || typeof actual !== "object") return false;
    return Object.entries(expected).every(([k, v]) => partial((actual as Record<string, unknown>)[k], v));
  }
  try {
    assert.deepStrictEqual(actual, expected);
    return true;
  } catch {
    return false;
  }
}

function matchers(actual: unknown, not: boolean, label?: string) {
  const check = (ok: boolean, msg: string) => assert.ok(not ? !ok : ok, `${label ? `${label}: ` : ""}${not ? "not " : ""}${msg}`);
  return {
    toBe: (e: unknown) => check(Object.is(actual, e), `expected ${JSON.stringify(actual)} to be ${JSON.stringify(e)}`),
    toEqual: (e: unknown) => {
      if (not) return check(partial(actual, e) && partial(e, actual), `expected ${JSON.stringify(actual)} to equal ${JSON.stringify(e)}`);
      assert.deepStrictEqual(JSON.parse(JSON.stringify(actual ?? null)), JSON.parse(JSON.stringify(e ?? null)), label);
    },
    toMatchObject: (e: unknown) => check(partial(actual, e), `expected ${JSON.stringify(actual)} to match ${JSON.stringify(e)}`),
    toBeTruthy: () => check(!!actual, `expected ${JSON.stringify(actual)} to be truthy`),
    toBeFalsy: () => check(!actual, `expected ${JSON.stringify(actual)} to be falsy`),
    toBeUndefined: () => check(actual === undefined, `expected ${JSON.stringify(actual)} to be undefined`),
    toBeNull: () => check(actual === null, `expected ${JSON.stringify(actual)} to be null`),
    toMatch: (re: RegExp | string) => check(typeof actual === "string" && (typeof re === "string" ? actual.includes(re) : re.test(actual)), `expected ${JSON.stringify(actual)?.slice(0, 300)} to match ${re}`),
    toContain: (x: unknown) => check(typeof actual === "string" ? actual.includes(String(x)) : Array.isArray(actual) && actual.some((a) => partial(a, x)), `expected ${JSON.stringify(actual)?.slice(0, 300)} to contain ${JSON.stringify(x)}`),
    toHaveLength: (n: number) => check((actual as { length?: number })?.length === n, `expected length ${(actual as { length?: number })?.length} to be ${n}`),
    toHaveProperty: (k: string) => check(!!actual && typeof actual === "object" && k in (actual as object), `expected an object with ${k}`),
    toBeCloseTo: (e: number, dp = 2) => check(Math.abs(Number(actual) - e) < 10 ** -dp / 2, `expected ${actual} to be close to ${e}`),
    toBeGreaterThan: (e: number) => check(Number(actual) > e, `expected ${actual} > ${e}`),
    toBeLessThan: (e: number) => check(Number(actual) < e, `expected ${actual} < ${e}`),
    toBeGreaterThanOrEqual: (e: number) => check(Number(actual) >= e, `expected ${actual} >= ${e}`),
    toThrow: (re?: RegExp) => {
      let threw: unknown = null;
      try {
        (actual as () => unknown)();
      } catch (e) {
        threw = e;
      }
      check(!!threw && (!re || re.test(String((threw as Error)?.message ?? threw))), `expected a throw${re ? ` matching ${re}` : ""}`);
    },
  };
}

export function expect(actual: unknown, label?: string) {
  return {
    ...matchers(actual, false, label),
    not: matchers(actual, true, label),
    /** `await expect(promise).rejects.toThrow(/why/)`. */
    rejects: {
      toThrow: async (re?: RegExp) => {
        let threw: unknown = null;
        try {
          await (actual as Promise<unknown>);
        } catch (e) {
          threw = e;
        }
        assert.ok(!!threw && (!re || re.test(String((threw as Error)?.message ?? threw))), `${label ? `${label}: ` : ""}expected a rejection${re ? ` matching ${re}` : ""}`);
      },
    },
  };
}
