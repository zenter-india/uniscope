import { IsIn, IsOptional, IsString, IsUUID, Length } from 'class-validator';

const STORY_REACTIONS = [
  'HELPFUL',
  'SAME_HERE',
  'INSPIRING',
  'INSIGHTFUL',
  'SUPPORT',
  'CELEBRATE',
  'GUIDED',
  'LOVED',
  'HONEST',
];

export class SendMessageDto {
  @IsString()
  @Length(1, 4000)
  text!: string;

  /** Client-generated UUID, one per logical send attempt — lets
   * ChatService.sendMessage dedupe a retried/double-tapped POST into the
   * original message instead of creating a duplicate. Optional so an older
   * client build (or a future non-Flutter caller) that doesn't send one
   * still works, just without retry-safety. */
  @IsOptional()
  @IsUUID()
  clientMessageId?: string;

  /** The story this message replies to (a CommunityPost id). The server only
   * keeps it when that story is still up and belongs to the other person in
   * the chat; otherwise the message is sent as a plain one. */
  @IsOptional()
  @IsUUID()
  storyPostId?: string;

  /** A CommunityReaction name, when the message is a reaction to the story
   * (its text is the reaction's label). Ignored without a valid story. */
  @IsOptional()
  @IsIn(STORY_REACTIONS)
  storyReaction?: string;
}
