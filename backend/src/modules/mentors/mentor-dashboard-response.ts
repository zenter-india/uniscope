export interface MentorDashboardRecentSession {
  id: string;
  aspirantId: string;
  aspirantDisplayName: string;
  /** CHAT | AUDIO_CALL — the requirements brief asks for session type on
   * the Recent Sessions row. */
  type: string;
  /** Always COMPLETED today (see `getDashboardStats` — the recent-sessions
   * query is scoped to completed sessions only), kept as a real field
   * rather than a hardcoded label so a future broadening of that query
   * doesn't silently start lying. */
  status: string;
  endedAt: Date | null;
  billedMinutes: number;
  earnedMinor: number;
}

export interface MentorDashboardStatsResponse {
  todaysSessionsCount: number;
  minutesConsultedToday: number;
  todaysEarningsMinor: number;
  weeklyEarningsMinor: number;
  monthlyEarningsMinor: number;
  totalSessionsCount: number;
  totalMinutesConsulted: number;
  /** Lifetime SESSION_CREDIT total (for the "Share your impact" card). */
  totalEarningsMinor: number;
  /** Distinct students with at least one completed session. */
  studentsHelpedCount: number;
  /** Chat conversations this mentor has had (accepted or later). */
  chatsCount: number;
  rating: number | null;
  reviewCount: number;
  recentSessions: MentorDashboardRecentSession[];
}

export function toMentorDashboardStatsResponse(input: {
  todaysSessionsCount: number;
  minutesConsultedToday: number;
  todaysEarningsMinor: number;
  weeklyEarningsMinor: number;
  monthlyEarningsMinor: number;
  totalSessionsCount: number;
  totalMinutesConsulted: number;
  totalEarningsMinor: number;
  studentsHelpedCount: number;
  chatsCount: number;
  rating: { average: number | null; count: number } | undefined;
  recentSessions: MentorDashboardRecentSession[];
}): MentorDashboardStatsResponse {
  return {
    todaysSessionsCount: input.todaysSessionsCount,
    minutesConsultedToday: input.minutesConsultedToday,
    todaysEarningsMinor: input.todaysEarningsMinor,
    weeklyEarningsMinor: input.weeklyEarningsMinor,
    monthlyEarningsMinor: input.monthlyEarningsMinor,
    totalSessionsCount: input.totalSessionsCount,
    totalMinutesConsulted: input.totalMinutesConsulted,
    totalEarningsMinor: input.totalEarningsMinor,
    studentsHelpedCount: input.studentsHelpedCount,
    chatsCount: input.chatsCount,
    rating: input.rating?.average ?? null,
    reviewCount: input.rating?.count ?? 0,
    recentSessions: input.recentSessions,
  };
}
