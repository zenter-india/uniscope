// Shapes returned by the backend's /admin/community endpoints.

export interface CommunityPerson {
  id: string;
  displayName: string;
  uniqueId: string | null;
  role: string;
  banned?: boolean;
}

export interface CommunityReportData {
  id: string;
  kind: 'POST' | 'COMMENT';
  reason: string;
  details: string | null;
  status: 'OPEN' | 'RESOLVED' | 'DISMISSED';
  adminNote: string | null;
  createdAt: string;
  resolvedAt: string | null;
  reporter: CommunityPerson;
  postId: string | null;
  commentId: string | null;
  target: { text: string; status: string; author: CommunityPerson } | null;
}

export interface CommunityPostData {
  id: string;
  type: string;
  text: string;
  status: 'VISIBLE' | 'HIDDEN' | 'DELETED';
  createdAt: string;
  editedAt: string | null;
  hiddenAt: string | null;
  author: CommunityPerson;
  commentCount: number;
  reactionCount: number;
  openReports: number;
}

export interface CommunityCommentData {
  id: string;
  text: string;
  status: 'VISIBLE' | 'HIDDEN' | 'DELETED';
  createdAt: string;
  author: CommunityPerson;
  openReports: number;
}

export interface CommunityBanData {
  user: CommunityPerson;
  reason: string | null;
  createdAt: string;
}

export const REASON_LABELS: Record<string, string> = {
  SPAM: 'Spam',
  MISINFORMATION: 'Misinformation',
  HARASSMENT: 'Harassment',
  IMPERSONATION: 'Impersonation',
  INAPPROPRIATE: 'Inappropriate content',
  ABUSIVE_LANGUAGE: 'Abusive language',
  OFF_PLATFORM_PAYMENT_REQUEST: 'Off-platform payment request',
  OTHER: 'Other',
};

/** Shows a post's *highlight* stars as plain text for review. */
export const plainText = (text: string) => text.replace(/\*/g, '');

export const formatWhen = (iso: string) =>
  new Date(iso).toLocaleString('en-IN', {
    day: 'numeric',
    month: 'short',
    hour: 'numeric',
    minute: '2-digit',
    timeZone: 'Asia/Kolkata',
  });
