import { Injectable } from '@nestjs/common';
import { CommunityWordKind } from '@prisma/client';
import { PrismaService } from '../../../database/prisma/prisma.service.js';
import { BLOCKED_WORDS, compileWordMatcher, findWithMatcher } from './blocked-words.js';

/** How long the merged list is kept before it is read again. Changes made
 * from the admin panel clear it at once on this server; other servers pick
 * them up within this time. */
const CACHE_MS = 60_000;

interface Effective {
  words: string[];
  matcher: RegExp | null;
  at: number;
}

/**
 * The abusive-word list actually in force: the built-in list
 * (moderation/blocked-words.ts), plus words an admin added (BLOCK), minus
 * words an admin cleared as false alarms (ALLOW). Admins edit it from the
 * panel's Community page; no deploy needed.
 */
@Injectable()
export class WordListService {
  private cache: Effective | null = null;

  constructor(private readonly prisma: PrismaService) {}

  private async load(): Promise<Effective> {
    if (this.cache && Date.now() - this.cache.at < CACHE_MS) return this.cache;
    const rules = await this.prisma.communityWordRule.findMany({
      select: { word: true, kind: true },
    });
    const allow = new Set(
      rules.filter((r) => r.kind === CommunityWordKind.ALLOW).map((r) => r.word),
    );
    const block = rules.filter((r) => r.kind === CommunityWordKind.BLOCK).map((r) => r.word);
    const words = [...new Set([...BLOCKED_WORDS, ...block])].filter((w) => !allow.has(w));
    this.cache = {
      words,
      matcher: words.length > 0 ? compileWordMatcher(words) : null,
      at: Date.now(),
    };
    return this.cache;
  }

  /** Forget the cached list (after an admin change). */
  invalidate(): void {
    this.cache = null;
  }

  /** Every word currently blocked (sent to the app so it can warn early). */
  async words(): Promise<string[]> {
    return (await this.load()).words;
  }

  /** The blocked words found in [text], as written. Empty when clean. */
  async find(text: string): Promise<string[]> {
    const { matcher } = await this.load();
    return matcher ? findWithMatcher(matcher, text) : [];
  }
}
