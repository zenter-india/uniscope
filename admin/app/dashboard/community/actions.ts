'use server';

import { revalidatePath } from 'next/cache';
import { backendFetch } from '../../../lib/backend';
import type { CommunityCommentData, CommunityWordList } from './types';

const PATH = '/dashboard/community';

export async function setPostStatus(postId: string, status: 'VISIBLE' | 'HIDDEN'): Promise<void> {
  await backendFetch(`/admin/community/posts/${postId}`, {
    method: 'PATCH',
    body: JSON.stringify({ status }),
  });
  revalidatePath(PATH);
}

export async function setCommentStatus(
  commentId: string,
  status: 'VISIBLE' | 'HIDDEN',
): Promise<void> {
  await backendFetch(`/admin/community/comments/${commentId}`, {
    method: 'PATCH',
    body: JSON.stringify({ status }),
  });
  revalidatePath(PATH);
}

export async function resolveCommunityReport(
  reportId: string,
  status: 'RESOLVED' | 'DISMISSED',
  opts: { adminNote?: string; hideContent?: boolean } = {},
): Promise<void> {
  await backendFetch(`/admin/community/reports/${reportId}`, {
    method: 'PATCH',
    body: JSON.stringify({
      status,
      ...(opts.adminNote && { adminNote: opts.adminNote }),
      ...(opts.hideContent && { hideContent: true }),
    }),
  });
  revalidatePath(PATH);
}

export async function banFromCommunity(userId: string, reason?: string): Promise<void> {
  await backendFetch('/admin/community/bans', {
    method: 'POST',
    body: JSON.stringify({ userId, ...(reason && { reason }) }),
  });
  revalidatePath(PATH);
}

export async function unbanFromCommunity(userId: string): Promise<void> {
  await backendFetch(`/admin/community/bans/${userId}`, { method: 'DELETE' });
  revalidatePath(PATH);
}

/** Adds a word to block, or clears a built-in word as a false alarm. */
export async function setCommunityWord(
  word: string,
  kind: 'BLOCK' | 'ALLOW',
): Promise<CommunityWordList> {
  return backendFetch<CommunityWordList>('/admin/community/words', {
    method: 'POST',
    body: JSON.stringify({ word, kind }),
  });
}

/** Removes an admin rule: an added word stops being blocked, a cleared one is blocked again. */
export async function removeCommunityWord(word: string): Promise<CommunityWordList> {
  return backendFetch<CommunityWordList>(`/admin/community/words/${encodeURIComponent(word)}`, {
    method: 'DELETE',
  });
}

/** What the filters would say about [text], without posting anything. */
export async function checkCommunityText(
  text: string,
): Promise<{ blockedWords: string[]; contacts: string[] }> {
  return backendFetch('/admin/community/words/check', {
    method: 'POST',
    body: JSON.stringify({ text }),
  });
}

export async function loadPostComments(postId: string): Promise<CommunityCommentData[]> {
  const res = await backendFetch<{ data: CommunityCommentData[] }>(
    `/admin/community/posts/${postId}/comments`,
  );
  return res.data;
}
