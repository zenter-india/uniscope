import { IsIn, IsOptional, IsString, Length, Matches } from 'class-validator';
import { CUSTOM_DEGREE_SUBMIT_STREAMS } from '../custom-degree-streams.js';

/** Letters (any script), digits, spaces and the punctuation real degree names
 * use — "B.Pharm", "M.Sc (Nursing)", "Diploma in X/Y", "B.A. & LL.B". */
export const DEGREE_NAME_PATTERN = /^[\p{L}\p{N} .,&()'/+-]+$/u;

export const DEGREE_NAME_MESSAGE =
  "name can only contain letters, numbers, spaces and . , & ( ) ' / + -";

export class SubmitCustomDegreeDto {
  /** One of the app's fixed streams, or "Others" when the person typed their
   * own stream — then an admin picks the real stream before it is shown. */
  @IsIn(CUSTOM_DEGREE_SUBMIT_STREAMS)
  stream!: string;

  /** Only with stream "Others": the stream name the person typed. */
  @IsOptional()
  @IsString()
  @Length(2, 60)
  @Matches(DEGREE_NAME_PATTERN, { message: DEGREE_NAME_MESSAGE })
  requestedStream?: string;

  @IsString()
  @Length(2, 50)
  @Matches(DEGREE_NAME_PATTERN, { message: DEGREE_NAME_MESSAGE })
  name!: string;
}
