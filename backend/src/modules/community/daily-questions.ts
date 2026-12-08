/**
 * "Question of the day" on Home (UNI-41): one easy prompt that anyone can
 * answer in a line. The day picks the question, so everybody sees the same
 * one and it changes at midnight (UTC). Add new ones at the end; reordering
 * the list changes which question falls on which day.
 */
export const DAILY_QUESTIONS: readonly string[] = [
  'What surprised you most in your first week of college?',
  'What do you wish you had known before joining your course?',
  'What is one thing about your college that no brochure tells you?',
  'What is the best study habit you picked up this year?',
  'How did you decide between two colleges?',
  'What does a normal day look like in your hostel?',
  'What is one mistake to avoid during counselling?',
  'Which teacher or senior changed how you study?',
  'What is the most useful thing you learned outside class?',
  'What would you tell a 12th-grader who is feeling stuck right now?',
  'What did you worry about before joining that turned out fine?',
  'What is the food like at your college mess, honestly?',
  'What is one skill that helps you more than your marks do?',
  'How do you handle exam stress?',
  'What is your favourite place on your campus?',
  'What helped you the most when you moved to a new city?',
  'What is one thing you would do differently if you started again?',
  'How early did you start preparing, and would you change it?',
  'What is the one question you wish someone had answered for you?',
  'What is something small that made your week better?',
  'How do you balance study, rest and friends?',
  'What is the best advice a senior ever gave you?',
  'What do you look for first when you visit a campus?',
  'What is a myth about your course that you can clear up?',
  'What is one thing about your college that you are proud of?',
  'How do you pick a good mentor?',
  'What would make choosing a college easier for you?',
  'What is the hardest part of your first year?',
  'What helped you stay consistent when motivation dropped?',
  'What is one thing you are looking forward to this month?',
];

/** The question for [date] (the same for everyone on a given UTC day). */
export function questionForDay(date: Date = new Date()): { text: string; day: number } {
  const day = Math.floor(date.getTime() / 86_400_000);
  return { text: DAILY_QUESTIONS[day % DAILY_QUESTIONS.length], day };
}
