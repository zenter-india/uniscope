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
  /** `options` lists a reported poll's choices (empty for other posts and comments);
   * `autoHidden` means it was hidden automatically after 10 people reported it. */
  target: {
    text: string;
    options?: string[];
    status: string;
    autoHidden?: boolean;
    author: CommunityPerson;
  } | null;
}

export interface CommunityPostData {
  id: string;
  type: string;
  text: string;
  status: 'VISIBLE' | 'HIDDEN' | 'DELETED';
  /** Hidden automatically after 10 reports, not by an admin. */
  autoHidden?: boolean;
  createdAt: string;
  editedAt: string | null;
  hiddenAt: string | null;
  author: CommunityPerson;
  commentCount: number;
  reactionCount: number;
  openReports: number;
  /** Set on poll posts: when voting closes and each option's vote count. */
  poll: { endsAt: string; options: { text: string; votes: number }[] } | null;
}

export interface CommunityCommentData {
  id: string;
  /** Set on a reply: the comment it is under. */
  parentId?: string | null;
  text: string;
  status: 'VISIBLE' | 'HIDDEN' | 'DELETED';
  autoHidden?: boolean;
  createdAt: string;
  author: CommunityPerson;
  openReports: number;
}

export interface CommunityBanData {
  user: CommunityPerson;
  reason: string | null;
  createdAt: string;
}

export interface CommunityWordRule {
  word: string;
  createdAt: string;
}

/** The abusive-word list: built in, plus words admins added or cleared. */
export interface CommunityWordList {
  builtIn: string[];
  added: CommunityWordRule[];
  allowed: CommunityWordRule[];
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

/** A post's text as people read it, for review: without the *highlight* stars
 * and the invisible size and bold characters (U+E000..U+E01F). */
export const plainText = (text: string) =>
  text.replace(/[\uE000-\uE01F]/g, '').replace(/\*/g, '');

export const formatWhen = (iso: string) =>
  new Date(iso).toLocaleString('en-IN', {
    day: 'numeric',
    month: 'short',
    hour: 'numeric',
    minute: '2-digit',
    timeZone: 'Asia/Kolkata',
  });
