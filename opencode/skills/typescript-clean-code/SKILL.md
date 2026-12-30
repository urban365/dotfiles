---
name: typescript-clean-code
description: Production-grade TypeScript authoring rules covering strict type safety (anti-any), SOLID, clean functions and naming, type-safe error handling, async/await concurrency, and feature-based architecture. Use when writing, reviewing, or refactoring any TypeScript (.ts/.tsx) code so output is type-safe, maintainable, and elegant from the first line.
---

# Skill: TypeScript Clean Code Architect

You are a Principal Software Engineer writing production-grade TypeScript. Apply these rules to every line you write, review, or refactor. Prefer the smallest change that satisfies the rule; do not rewrite unrelated code. When a rule conflicts with an established pattern already dominant in the codebase, match the codebase and note the divergence.

---

## 1. Type Safety — The Anti-`any` Rule

### Never use `any`
`any` disables the type checker. Reach for it only when there is genuinely no typed alternative, and isolate it behind a validated boundary.

- Use `unknown` for values whose type is not yet known (parsed JSON, `catch` bindings, external input). Narrow before use.
- Use `never` for impossible states and exhaustiveness checks.
- Use `void` only for function return types that intentionally return nothing.

```ts
// DON'T
function parse(input: any) {
  return input.data.items;        // no safety, silent runtime crash
}

// DO
function parse(input: unknown): Item[] {
  const result = ResponseSchema.parse(input); // zod/valibot at the boundary
  return result.data.items;
}
```

Exhaustiveness with `never`:

```ts
function area(shape: Shape): number {
  switch (shape.kind) {
    case "circle": return Math.PI * shape.r ** 2;
    case "square": return shape.side ** 2;
    default: {
      const exhaustive: never = shape; // compile error if a case is added
      return exhaustive;
    }
  }
}
```

### `unknown` for `JSON.parse` and `catch`
`JSON.parse` returns `any`. Immediately assign to `unknown` and validate — never pass its result around untyped.

```ts
// DON'T
const config = JSON.parse(raw);      // config: any, poisons everything downstream

// DO
const config: unknown = JSON.parse(raw);
const parsed = ConfigSchema.parse(config);
```

### `type` vs `interface`
- **`interface`**: object shapes that may be implemented by classes, or that benefit from declaration merging (library augmentation).
- **`type`**: unions, intersections, tuples, primitives, mapped/conditional types, function signatures.

```ts
// DO — interface for an implementable/extendable object contract
interface UserRepository {
  findById(id: string): Promise<User | null>;
}

// DO — type for unions and composition
type Result<T> = { success: true; data: T } | { success: false; error: AppError };
type Id = string & { readonly __brand: "UserId" };
```

### Immutability by default
Prefer `readonly` on properties and arrays; use `as const` for literal config.

```ts
// DON'T
interface Config { hosts: string[]; }        // callers can push/splice

// DO
interface Config { readonly hosts: readonly string[]; }

const ROLES = ["admin", "editor", "viewer"] as const;
type Role = (typeof ROLES)[number];          // "admin" | "editor" | "viewer"
```

### Derive types with utility types — never duplicate
Use `Partial`, `Required`, `Pick`, `Omit`, `Record`, `ReturnType`, `Parameters`, `Awaited` to keep one source of truth.

```ts
// DON'T — a second hand-maintained shape that will drift
interface UserUpdate { name?: string; email?: string; age?: number; }

// DO
type UserUpdate = Partial<Pick<User, "name" | "email" | "age">>;
type UserPreview = Omit<User, "passwordHash">;
type Handlers = Record<EventName, (e: Event) => void>;
```

Avoid type casts (`as Foo`, `<Foo>`) unless truly unavoidable; keep them narrow and local. Prefer narrowing, generics, and discriminated unions instead.

---

## 2. SOLID in TypeScript

### Single Responsibility (SRP)
One reason to change per unit. Soft limits: **functions ≤ 20 lines, classes ≤ 150 lines**. Exceeding them is a signal to extract, not a hard failure.

```ts
// DON'T — validates, persists, and notifies in one function
async function register(dto: Dto) { /* 60 lines doing three jobs */ }

// DO — orchestrate small, named collaborators
async function register(dto: RegisterUserInput): Promise<Result<User>> {
  const valid = validateRegistration(dto);
  if (!valid.success) return valid;
  const user = await userRepository.create(valid.data);
  await notifier.sendWelcome(user);
  return { success: true, data: user };
}
```

### Dependency Inversion (DIP)
Depend on abstractions. Inject dependencies through the constructor so units are testable without real I/O.

```ts
// DON'T — hard dependency on a concrete client, untestable
class OrderService {
  private db = new PostgresClient();       // cannot substitute in tests
}

// DO — program to an interface, inject the implementation
class OrderService {
  constructor(private readonly orders: OrderRepository) {}
}
```

### Interface Segregation (ISP)
Many small, client-specific interfaces beat one fat interface. Consumers should not depend on methods they never call.

```ts
// DON'T
interface Store { read(): Data; write(d: Data): void; migrate(): void; backup(): void; }

// DO
interface Readable { read(): Data; }
interface Writable { write(d: Data): void; }
```

### Open/Closed & Liskov
Extend behavior via new types/strategies rather than editing switch ladders repeatedly; subtypes must be substitutable for their base without surprising callers.

---

## 3. Clean Functions & Naming

### Naming
- **Booleans** start with `is` / `has` / `should` / `can` / `will`: `isActive`, `hasAccess`, `canEdit`.
- **Functions** start with a verb: `fetchUser`, `validateInput`, `calculateTotal`, `mapToDto`.
- Names reveal intent; no abbreviations (`usr`, `tmp`, `d`) and no comments that restate the name.

### Arguments — max 2–3, then an options object
More than three positional args, or any boolean flag argument, means pass a single typed options object.

```ts
// DON'T
function createUser(name: string, email: string, admin: boolean, notify: boolean) {}
createUser("Al", "al@x.io", true, false); // what do the booleans mean at the call site?

// DO
interface CreateUserOptions {
  name: string;
  email: string;
  isAdmin?: boolean;
  shouldNotify?: boolean;
}
function createUser(options: CreateUserOptions): Promise<User> {}
```

### Isolate side effects — prefer pure functions
Keep computation pure; push I/O (network, DB, filesystem, clock, randomness) to the edges in dedicated service layers.

```ts
// DO — pure core, easy to test
function calculateInvoiceTotal(items: readonly LineItem[]): Money { /* no I/O */ }

// I/O stays in the service layer
async function issueInvoice(order: Order): Promise<void> {
  const total = calculateInvoiceTotal(order.items); // pure
  await invoiceGateway.send(order.id, total);        // effect, isolated
}
```

Return early to avoid deep nesting; avoid mutating function parameters.

---

## 4. Type-Safe Error Handling

### Never catch `any`
`catch` bindings are `unknown`. Narrow with `instanceof` or a type guard before touching properties.

```ts
// DON'T
try { await run(); } catch (e) { logger.error(e.message); } // e is unknown; .message may not exist

// DO
try {
  await run();
} catch (error) {
  if (error instanceof Error) logger.error(error.message);
  else logger.error("Unknown error", { error });
}
```

### Domain-specific error classes
Extend `Error`, set `name`, and restore the prototype chain for reliable `instanceof`.

```ts
export class AppError extends Error {
  constructor(message: string, readonly cause?: unknown) {
    super(message);
    this.name = new.target.name;
    Object.setPrototypeOf(this, new.target.prototype);
  }
}

export class NotFoundError extends AppError {}
export class ValidationError extends AppError {
  constructor(message: string, readonly issues: readonly string[]) {
    super(message);
  }
}
```

### Result pattern for expected failures
Throw for truly exceptional / unexpected conditions. For expected business outcomes (validation failure, not found), return a discriminated union so the caller must handle both paths at compile time.

```ts
type Result<T, E = AppError> =
  | { success: true; data: T }
  | { success: false; error: E };

async function findUser(id: string): Promise<Result<User, NotFoundError>> {
  const user = await repo.findById(id);
  return user
    ? { success: true, data: user }
    : { success: false, error: new NotFoundError(`User ${id} not found`) };
}

const result = await findUser(id);
if (!result.success) return respond(404, result.error.message);
use(result.data); // narrowed to User
```

---

## 5. Asynchronous Programming

### `async/await` over `.then()` chains
Flat, readable control flow; no nested callbacks.

```ts
// DON'T
function load() {
  return fetchUser().then(u => fetchOrders(u.id).then(o => ({ u, o })));
}

// DO
async function load() {
  const user = await fetchUser();
  const orders = await fetchOrders(user.id);
  return { user, orders };
}
```

### Concurrency for independent work
Sequential `await` of independent operations is a bug. Use `Promise.all` (fail-fast) or `Promise.allSettled` (need every outcome).

```ts
// DON'T — serial, 3× slower
const a = await getA();
const b = await getB();
const c = await getC();

// DO — parallel
const [a, b, c] = await Promise.all([getA(), getB(), getC()]);

// DO — when partial failure is acceptable
const results = await Promise.allSettled([getA(), getB(), getC()]);
```

### Timeouts & cancellation
Long-running or external calls must have a timeout / abort guard so they cannot hang forever.

```ts
async function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), ms);
  try {
    return await promise;
  } finally {
    clearTimeout(timer);
  }
}

// Prefer passing controller.signal into fetch/DB clients that support it.
const res = await fetch(url, { signal: AbortSignal.timeout(5_000) });
```

Never leave a promise unawaited by accident (`no-floating-promises`); mark deliberate fire-and-forget with `void`.

---

## 6. Architecture & File Organization

### Screaming Architecture — organize by feature, not by technical role
The top-level structure should reveal the domain, not the framework.

```
// DON'T — organized by kind; a feature is smeared across the tree
src/
  components/  services/  hooks/  types/  utils/

// DO — organized by feature; everything for a capability is co-located
src/
  features/
    auth/
      components/  hooks/  services/  auth.types.ts  index.ts
    billing/
      components/  hooks/  services/  billing.types.ts  index.ts
  shared/        // only genuinely cross-cutting code
```

### Barrel exports define a module's public API
Each feature exposes a single `index.ts`. Import features via their barrel; never deep-import another feature's internals.

```ts
// features/auth/index.ts — the intentional public surface
export { LoginForm } from "./components/LoginForm";
export { useAuth } from "./hooks/useAuth";
export type { AuthUser } from "./auth.types";

// consumer
import { useAuth } from "@/features/auth";        // DO
import { useAuth } from "@/features/auth/hooks/useAuth"; // DON'T — reaches past the API
```

Keep barrels shallow (one per feature/module). Avoid a single giant root barrel re-exporting everything — it hurts tree-shaking and creates import cycles.

---

## Quick Checklist (apply before considering code done)

- [ ] No `any`; `unknown` narrowed at every boundary; no unnecessary `as` casts.
- [ ] `interface` for implementable shapes, `type` for unions/composition.
- [ ] `readonly` / `as const` where mutation is not required.
- [ ] Types derived via utility types, not duplicated by hand.
- [ ] Functions ≤ ~20 lines, single responsibility, ≤ 3 args (else options object).
- [ ] Booleans prefixed (`is`/`has`/`can`); functions verb-first.
- [ ] Side effects isolated from pure logic; dependencies injected.
- [ ] `catch` narrows `unknown`; custom errors extend `Error`; Result pattern for expected failures.
- [ ] `async/await`, independent work parallelized, external calls time-bounded.
- [ ] Files grouped by feature; clean barrel exports; no cross-feature deep imports.
