/**
 * UNI-43 Phase 1 — give a uniqueId (= referral code) to every aspirant and
 * mentor who already has a stream but no ID yet.
 *
 * Why they're missing one: UsersService.ensureUniqueId only hands an ID out
 * lazily — the next time the user opens the app (GET /users/me) or saves
 * their profile. Anyone who hasn't opened the app since IDs shipped is still
 * waiting. Referrals need every real user to have a code, so this assigns
 * them now, exactly as if each user had opened the app: same helper, same
 * counter table, same format (stream from their own profile, year = now).
 *
 * Users WITHOUT a stream are left alone on purpose — they quit sign-up
 * before the (compulsory) stream step and get their ID when they finish.
 * IDs that already exist are never touched.
 *
 * Usage (from backend/, after `npm run build`):
 *   node scripts/backfill-unique-ids.mjs                  # dry run, local DB only
 *   node scripts/backfill-unique-ids.mjs --apply          # write, local DB only
 *   ... --allow-remote                                    # needed for any non-local DB
 *
 * Idempotent: re-running only picks up users still without an ID.
 */
import { createRequire } from 'node:module';
import { PrismaClient } from '@prisma/client';
import { PrismaPg } from '@prisma/adapter-pg';
import 'dotenv/config';

const require = createRequire(import.meta.url);
const { streamCodeFor, bucketKeyFor, buildUniqueId } = require(
  '../dist/common/helpers/unique-id.helper.js',
);

const APPLY = process.argv.includes('--apply');
const ALLOW_REMOTE = process.argv.includes('--allow-remote');

const url = process.env.DATABASE_URL ?? '';
const host = (() => {
  try {
    return new URL(url).hostname;
  } catch {
    return '';
  }
})();
const isLocal = ['localhost', '127.0.0.1', '::1'].includes(host);
if (!isLocal && !ALLOW_REMOTE) {
  console.error(
    `Refusing to run against "${host || 'unknown host'}". This script only runs on a local database unless --allow-remote is passed.`,
  );
  process.exit(1);
}
console.log(`Database: ${host} ${isLocal ? '(local)' : '(REMOTE)'} — ${APPLY ? 'APPLY' : 'dry run'}`);

const prisma = new PrismaClient({ adapter: new PrismaPg({ connectionString: url }) });

const candidates = await prisma.user.findMany({
  where: {
    uniqueId: null,
    role: { in: ['ASPIRANT', 'MENTOR'] },
    profile: { stream: { not: null } },
  },
  select: { id: true, role: true, createdAt: true, profile: { select: { stream: true } } },
  // Oldest accounts get the lowest numbers.
  orderBy: { createdAt: 'asc' },
});
const todo = candidates.filter((u) => (u.profile?.stream ?? '').trim() !== '');

const skippedNoStream = await prisma.user.count({
  where: {
    uniqueId: null,
    role: { in: ['ASPIRANT', 'MENTOR'] },
    OR: [{ profile: null }, { profile: { stream: null } }, { profile: { stream: '' } }],
  },
});

const tally = {};
let assigned = 0;
let failed = 0;
for (const u of todo) {
  const prefix = u.role === 'MENTOR' ? 'M' : 'A';
  const streamCode = streamCodeFor(u.profile.stream);
  const key = `${prefix}${streamCode}`;
  tally[key] = (tally[key] ?? 0) + 1;
  if (!APPLY) continue;

  const enrolledAt = new Date();
  const bucketKey = bucketKeyFor(prefix, streamCode, enrolledAt);
  const rows = await prisma.$queryRaw`
    INSERT INTO id_sequence_counters (bucket_key, next_value)
    VALUES (${bucketKey}, 2)
    ON CONFLICT (bucket_key)
    DO UPDATE SET next_value = id_sequence_counters.next_value + 1
    RETURNING next_value - 1 AS assigned
  `;
  const uniqueId = buildUniqueId(prefix, streamCode, enrolledAt, Number(rows[0].assigned));
  try {
    // uniqueId: null in the filter so a user who got an ID meanwhile (opened
    // the app while this ran) is never overwritten.
    const res = await prisma.user.updateMany({
      where: { id: u.id, uniqueId: null },
      data: { uniqueId },
    });
    if (res.count === 1) assigned++;
  } catch (err) {
    failed++;
    console.error(`  could not assign ${uniqueId} to user ${u.id}: ${err.message}`);
  }
}

console.log(`Users with a stream but no ID: ${todo.length}`);
for (const [k, n] of Object.entries(tally).sort()) console.log(`  ${k}…  ${n}`);
console.log(`Left alone (no stream yet, unfinished sign-up): ${skippedNoStream}`);
if (APPLY) console.log(`Assigned: ${assigned}${failed ? `, failed: ${failed}` : ''}`);
else console.log('Dry run — nothing written. Re-run with --apply to assign.');

await prisma.$disconnect();
