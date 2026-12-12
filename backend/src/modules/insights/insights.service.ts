import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { decryptFieldSafe } from '../../common/helpers/profile-encryption.helper.js';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { resolveMoneyRange } from '../money/money-range.js';
import type { InsightsQueryDto } from './dto/insights-query.dto.js';
import {
  buildRankingQuery,
  type InsightSide,
  type RankingParams,
} from './insights-ranking.js';
import { insightsCsv } from './insights-csv.js';

interface RankingRow {
  user_id: string;
  unique_id: string | null;
  display_name: string;
  role: string;
  total: number;
  chats: number;
  calls: number;
  connected: number;
  people: number;
  last_at: Date;
  matches: number;
}

export interface InsightRow {
  rank: number;
  userId: string;
  uniqueId: string | null;
  name: string;
  accountType: 'Aspirant' | 'Mentor' | 'Admin';
  total: number;
  chats: number;
  calls: number;
  connected: number;
  people: number;
  lastAt: string;
  /** The mobile number we hold, or null. */
  phone: string | null;
  /** Where the number came from: the app login or the website form. */
  phoneSource: 'app' | 'website' | null;
}

export interface InsightList {
  data: InsightRow[];
  /** People matching the filters, before the limit. */
  matches: number;
  range: { from: string; to: string } | null;
  all: boolean;
}

const ACCOUNT_TYPE: Record<string, InsightRow['accountType']> = {
  ASPIRANT: 'Aspirant',
  MENTOR: 'Mentor',
  ADMIN: 'Admin',
};

/** Read-only chat and call rankings for the admin Insights page. */
@Injectable()
export class InsightsService {
  constructor(private readonly prisma: PrismaService) {}

  /** The mentors people ask most. */
  mentors(query: InsightsQueryDto): Promise<InsightList> {
    return this.list('mentor', query);
  }

  /** The people who start the most chats or calls. */
  aspirants(query: InsightsQueryDto): Promise<InsightList> {
    return this.list('aspirant', query);
  }

  async exportMentorsCsv(query: InsightsQueryDto): Promise<string> {
    return insightsCsv((await this.mentors(query)).data, 'mentor');
  }

  async exportAspirantsCsv(query: InsightsQueryDto): Promise<string> {
    return insightsCsv((await this.aspirants(query)).data, 'aspirant');
  }

  private params(side: InsightSide, query: InsightsQueryDto): {
    params: RankingParams;
    range: { from: string; to: string } | null;
    all: boolean;
  } {
    const all = query.all === true;
    const resolved = all ? null : resolveMoneyRange(query);
    return {
      all,
      range: resolved?.range ?? null,
      params: {
        side,
        since: resolved ? resolved.since : new Date(0),
        until: resolved ? resolved.until : new Date(),
        kind: query.kind ?? 'both',
        outcome: query.outcome ?? 'all',
        sort: query.sort ?? 'total',
        q: query.q || undefined,
        accountType: query.accountType ?? 'all',
        minRequests: query.minRequests ?? 1,
        hasNumber: query.hasNumber === true,
        includeExcluded: query.includeExcluded === true,
        limit: query.limit ?? 30,
      },
    };
  }

  private async list(
    side: InsightSide,
    query: InsightsQueryDto,
  ): Promise<InsightList> {
    const { params, range, all } = this.params(side, query);
    const rows = await this.prisma.$queryRaw<RankingRow[]>(
      buildRankingQuery(params),
    );
    const phones = await this.phonesFor(rows.map((r) => r.user_id));
    return {
      all,
      range,
      matches: rows[0]?.matches ?? 0,
      data: rows.map((r, i) => {
        const phone = phones.get(r.user_id);
        return {
          rank: i + 1,
          userId: r.user_id,
          uniqueId: r.unique_id,
          name: r.display_name,
          accountType: ACCOUNT_TYPE[r.role] ?? 'Aspirant',
          total: r.total,
          chats: r.chats,
          calls: r.calls,
          connected: r.connected,
          people: r.people,
          lastAt: new Date(r.last_at).toISOString(),
          phone: phone?.phone ?? null,
          phoneSource: phone?.source ?? null,
        };
      }),
    };
  }

  /** The number we hold for each person: the one stored at app login, or the
   * one typed on the website form. Same rule as the user detail page. */
  private async phonesFor(
    ids: string[],
  ): Promise<Map<string, { phone: string; source: 'app' | 'website' }>> {
    const out = new Map<string, { phone: string; source: 'app' | 'website' }>();
    if (ids.length === 0) return out;
    const [users, leads] = await Promise.all([
      this.prisma.user.findMany({
        where: { id: { in: ids } },
        select: { id: true, phoneEncrypted: true },
      }),
      this.prisma.enrollmentLead.findMany({
        where: { convertedUserId: { in: ids } },
        select: { convertedUserId: true, phone: true },
        orderBy: { createdAt: 'desc' },
      } satisfies Prisma.EnrollmentLeadFindManyArgs),
    ]);
    for (const lead of leads) {
      if (lead.convertedUserId && lead.phone && !out.has(lead.convertedUserId)) {
        out.set(lead.convertedUserId, { phone: lead.phone, source: 'website' });
      }
    }
    for (const user of users) {
      const stored = decryptFieldSafe(user.phoneEncrypted);
      if (stored) out.set(user.id, { phone: stored, source: 'app' });
    }
    return out;
  }
}
