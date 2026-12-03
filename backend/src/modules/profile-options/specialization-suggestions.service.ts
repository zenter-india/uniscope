import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import {
  CustomDegreeStatus,
  Prisma,
  SpecializationSuggestion,
  UserRole,
} from '@prisma/client';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { tidyDegreeName } from './custom-degrees.service.js';
import { specializationKey } from './specialization-name.js';
import type {
  ReviewSpecializationSuggestionDto,
  SubmitSpecializationSuggestionDto,
} from './dto/specialization-suggestion.dto.js';

const DEFAULT_LIMIT = 30;
const MAX_LIMIT = 100;
/** Stops one account flooding the admin queue. */
const MAX_PENDING_PER_USER = 25;
/** The picker's own catch-all label — never a real specialization. */
const RESERVED_KEYS = new Set(['other', 'others']);

type SuggestionWithCollege = SpecializationSuggestion & {
  university: {
    id: string;
    name: string;
    state: string;
    city: string | null;
    isActive: boolean;
  };
};

export interface SpecializationSuggestionResponse {
  id: string;
  university: {
    id: string;
    name: string;
    state: string;
    city: string | null;
    isActive: boolean;
  };
  degree: string;
  name: string;
  status: CustomDegreeStatus;
  submissionCount: number;
  createdAt: Date;
  reviewedAt: Date | null;
  /** Only on an approval: the college was inactive and has now been published. */
  collegeActivated?: boolean;
}

/** One existing specialization name offered in the admin queue's dropdown. */
export interface SpecializationOption {
  name: string;
  /** How many active colleges list it under the degree. */
  colleges: number;
}

const COLLEGE_SELECT = {
  university: {
    select: { id: true, name: true, state: true, city: true, isActive: true },
  },
} as const;

function toResponse(
  row: SuggestionWithCollege,
  collegeActivated?: boolean,
): SpecializationSuggestionResponse {
  return {
    id: row.id,
    university: row.university,
    degree: row.degree,
    name: row.name,
    status: row.status,
    submissionCount: row.submissionCount,
    createdAt: row.createdAt,
    reviewedAt: row.reviewedAt,
    ...(collegeActivated !== undefined && { collegeActivated }),
  };
}

const isUsable = (name: string, nameKey: string) =>
  name.length >= 2 && nameKey.length <= 100 && !RESERVED_KEYS.has(nameKey);

/** Whether `list` already has this specialization — a spelling variant counts
 * (case, spacing, punctuation, "&" versus "and"). */
const sameName = (list: string[], name: string) => {
  const key = specializationKey(name);
  return list.some((s) => specializationKey(s) === key);
};

/**
 * Specializations a mentor entered for their own college that the college's
 * list doesn't have yet. An admin approves them; approving adds the
 * specialization to that college's Program for the degree (creating the
 * Program, and publishing the college, if need be), which is exactly what the
 * app's college picker reads — so the next person who picks the college sees it.
 */
@Injectable()
export class SpecializationSuggestionsService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * The spelling most colleges already use for this specialization under the
   * degree (ties: the alphabetically first), or `name` itself when it is new.
   * Only variants in capitals, spacing, punctuation or "&"/"and" are matched
   * (see `specializationKey`).
   */
  private async existingSpelling(
    db: Prisma.TransactionClient | PrismaService,
    degree: string,
    name: string,
  ): Promise<string> {
    const key = specializationKey(name);
    const programs = await db.program.findMany({
      where: { name: degree, isActive: true },
      select: { specializations: true },
    });
    const counts = new Map<string, number>();
    for (const program of programs) {
      for (const raw of program.specializations) {
        if (specializationKey(raw) !== key) continue;
        const spelled = tidyDegreeName(raw).name;
        counts.set(spelled, (counts.get(spelled) ?? 0) + 1);
      }
    }
    if (counts.size === 0) return name;
    return [...counts.entries()].sort(
      (a, b) => b[1] - a[1] || a[0].localeCompare(b[0]),
    )[0][0];
  }

  /** Follows "merged into" links to the college that is actually listed. */
  private async resolveCollegeId(
    db: Prisma.TransactionClient | PrismaService,
    id: string,
  ): Promise<string> {
    let current = id;
    for (let hop = 0; hop < 5; hop++) {
      const u = await db.university.findUnique({
        where: { id: current },
        select: { mergedIntoId: true },
      });
      if (!u) throw new NotFoundException('College not found');
      if (!u.mergedIntoId) return current;
      current = u.mergedIntoId;
    }
    return current;
  }

  async submit(
    userId: string,
    dto: SubmitSpecializationSuggestionDto,
  ): Promise<{ status: CustomDegreeStatus | 'ALREADY_LISTED' }> {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { role: true },
    });
    if (user?.role !== UserRole.MENTOR) {
      throw new ForbiddenException(
        'Only mentors can suggest a specialization for their college.',
      );
    }

    const { name, nameKey } = tidyDegreeName(dto.name);
    if (!isUsable(name, nameKey)) {
      throw new BadRequestException('Enter the name of the specialization.');
    }
    const degree = dto.degree.trim().toUpperCase();
    const universityId = await this.resolveCollegeId(
      this.prisma,
      dto.universityId,
    );

    // Already on the college's list — nothing to ask an admin about.
    const program = await this.prisma.program.findUnique({
      where: { universityId_name: { universityId, name: degree } },
      select: { specializations: true },
    });
    if (program && sameName(program.specializations, nameKey)) {
      return { status: 'ALREADY_LISTED' };
    }

    const pending = await this.prisma.specializationSuggestion.count({
      where: { firstSubmittedBy: userId, status: CustomDegreeStatus.PENDING },
    });
    if (pending >= MAX_PENDING_PER_USER) {
      throw new BadRequestException(
        'You already have several suggestions waiting for review.',
      );
    }

    const row = await this.prisma.specializationSuggestion.upsert({
      where: {
        universityId_degree_nameKey: { universityId, degree, nameKey },
      },
      create: { universityId, degree, name, nameKey, firstSubmittedBy: userId },
      update: { submissionCount: { increment: 1 } },
    });
    return { status: row.status };
  }

  /**
   * Every specialization name that any active, still-listed college has under
   * `degree` (e.g. all of MD/MS's), A–Z, with how many colleges list it. This
   * feeds the admin queue's dropdown, so an approval can pick the existing,
   * correctly spelled name ("MD - Microbiology") instead of retyping it from a
   * half-typed suggestion ("microb"). Names that differ only by case or extra
   * spaces are one entry, shown in their most common spelling.
   */
  async optionsForDegree(degree: string): Promise<SpecializationOption[]> {
    const key = degree.trim().toUpperCase();
    if (!key) throw new BadRequestException('Choose a degree first.');

    const programs = await this.prisma.program.findMany({
      where: { name: key, isActive: true, university: { mergedIntoId: null } },
      select: { specializations: true },
    });

    const byKey = new Map<
      string,
      { spellings: Map<string, number>; colleges: number }
    >();
    for (const program of programs) {
      const seenHere = new Set<string>();
      for (const raw of program.specializations) {
        const { name, nameKey } = tidyDegreeName(raw);
        if (!isUsable(name, nameKey)) continue;
        const groupKey = specializationKey(name);
        if (seenHere.has(groupKey)) continue;
        seenHere.add(groupKey);
        const entry = byKey.get(groupKey) ?? {
          spellings: new Map<string, number>(),
          colleges: 0,
        };
        entry.colleges += 1;
        entry.spellings.set(name, (entry.spellings.get(name) ?? 0) + 1);
        byKey.set(groupKey, entry);
      }
    }

    return [...byKey.values()]
      .map(({ spellings, colleges }) => ({
        // The spelling most colleges use (ties: the alphabetically first).
        name: [...spellings.entries()].sort(
          (a, b) => b[1] - a[1] || a[0].localeCompare(b[0]),
        )[0][0],
        colleges,
      }))
      .sort((a, b) => a.name.localeCompare(b.name));
  }

  async findAllForAdmin(query: {
    status?: CustomDegreeStatus;
    cursor?: string;
    limit?: number;
  }): Promise<{
    data: SpecializationSuggestionResponse[];
    nextCursor: string | null;
  }> {
    const take = Math.min(query.limit ?? DEFAULT_LIMIT, MAX_LIMIT);
    const rows = await this.prisma.specializationSuggestion.findMany({
      where: query.status ? { status: query.status } : undefined,
      include: COLLEGE_SELECT,
      // Most-requested first, so what matters most is at the top.
      orderBy: [
        { submissionCount: 'desc' },
        { createdAt: 'desc' },
        { id: 'asc' },
      ],
      take: take + 1,
      ...(query.cursor && { cursor: { id: query.cursor }, skip: 1 }),
    });
    const hasMore = rows.length > take;
    const page = hasMore ? rows.slice(0, take) : rows;
    return {
      data: page.map((r) => toResponse(r)),
      nextCursor: hasMore ? page[page.length - 1].id : null,
    };
  }

  async review(
    id: string,
    adminId: string,
    dto: ReviewSpecializationSuggestionDto,
  ): Promise<SpecializationSuggestionResponse> {
    const existing = await this.prisma.specializationSuggestion.findUnique({
      where: { id },
    });
    if (!existing) throw new NotFoundException('Suggestion not found');

    let name = existing.name;
    let nameKey = existing.nameKey;
    if (dto.name !== undefined) {
      const tidied = tidyDegreeName(dto.name);
      if (!isUsable(tidied.name, tidied.nameKey)) {
        throw new BadRequestException('Enter a valid specialization name.');
      }
      if (tidied.nameKey !== existing.nameKey) {
        const clash = await this.prisma.specializationSuggestion.findUnique({
          where: {
            universityId_degree_nameKey: {
              universityId: existing.universityId,
              degree: existing.degree,
              nameKey: tidied.nameKey,
            },
          },
        });
        if (clash) {
          throw new ConflictException(
            `"${clash.name}" is already suggested for this college — reject this one instead.`,
          );
        }
      }
      name = tidied.name;
      nameKey = tidied.nameKey;
    }

    const pending = dto.status === 'PENDING';
    const reviewData = {
      name,
      nameKey,
      status: dto.status,
      reviewedBy: pending ? null : adminId,
      reviewedAt: pending ? null : new Date(),
    };

    if (dto.status !== 'APPROVED') {
      const row = await this.prisma.specializationSuggestion.update({
        where: { id },
        data: reviewData,
        include: COLLEGE_SELECT,
      });
      return toResponse(row);
    }

    // Approve: map the specialization onto the college, publishing the college
    // if it is still the inactive row created when a mentor typed it.
    return this.prisma.$transaction(async (tx) => {
      const collegeId = await this.resolveCollegeId(tx, existing.universityId);
      const college = await tx.university.findUniqueOrThrow({
        where: { id: collegeId },
        select: { isActive: true },
      });
      let collegeActivated = false;
      if (!college.isActive) {
        await tx.university.update({
          where: { id: collegeId },
          data: { isActive: true },
        });
        collegeActivated = true;
      }

      // Use the spelling the degree already has, so approving "…and…" can't
      // add a second "…&…" next to it.
      const finalName = await this.existingSpelling(tx, existing.degree, name);
      const program = await tx.program.findUnique({
        where: {
          universityId_name: { universityId: collegeId, name: existing.degree },
        },
      });
      if (!program) {
        await tx.program.create({
          data: {
            universityId: collegeId,
            name: existing.degree,
            specializations: [finalName],
          },
        });
      } else if (!sameName(program.specializations, finalName)) {
        await tx.program.update({
          where: { id: program.id },
          data: {
            specializations: [...program.specializations, finalName],
            isActive: true,
          },
        });
      }

      const row = await tx.specializationSuggestion.update({
        where: { id },
        data: reviewData,
        include: COLLEGE_SELECT,
      });
      return toResponse(row, collegeActivated);
    });
  }
}
