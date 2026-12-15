import { ChatMessage } from '@prisma/client';

/** The story a message replies to, as the chat draws it. `available` is false
 * once the story has expired or been removed ("Story unavailable"); the
 * text and theme are only sent while it is still up. */
export interface StoryPreview {
  postId: string;
  available: boolean;
  text: string | null;
  theme: number | null;
}

export interface ChatMessageResponse {
  id: string;
  channelId: string;
  senderId: string;
  text: string;
  createdAt: Date;
  /** Set when the message replies to or reacts to a story. */
  story: StoryPreview | null;
  /** A CommunityReaction name when the message is a story reaction. */
  storyReaction: string | null;
}

export function toChatMessageResponse(
  message: ChatMessage,
  story: StoryPreview | null = null,
): ChatMessageResponse {
  return {
    id: message.id,
    channelId: message.channelId,
    senderId: message.senderId,
    text: message.text,
    createdAt: message.createdAt,
    story,
    storyReaction: story ? message.storyReaction : null,
  };
}
