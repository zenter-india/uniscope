'use client';

import { useState, useTransition } from 'react';
import { Badge, Button, Input, Textarea } from '../../../components/ui';
import { toast } from '../../../lib/toast';
import { checkCommunityText, removeCommunityWord, setCommunityWord } from './actions';
import type { CommunityWordList, CommunityWordRule } from './types';

/**
 * The abusive-word list: the built-in words, plus the ones added here, minus the
 * ones cleared here as false alarms. Changes apply to new posts and comments
 * within a minute. The tester shows what the filters would say about a piece
 * of text without posting anything.
 */
export function WordsPanel({ initial }: { initial: CommunityWordList }) {
  const [list, setList] = useState(initial);
  const [word, setWord] = useState('');
  const [text, setText] = useState('');
  const [result, setResult] = useState<{ blockedWords: string[]; contacts: string[] } | null>(null);
  const [showBuiltIn, setShowBuiltIn] = useState(false);
  const [pending, start] = useTransition();

  const run = (fn: () => Promise<CommunityWordList>, ok: string) =>
    start(async () => {
      try {
        setList(await fn());
        toast.success(ok);
      } catch (e) {
        toast.error(e instanceof Error ? e.message : 'Something went wrong');
      }
    });

  const submit = (kind: 'BLOCK' | 'ALLOW') => {
    const w = word.trim();
    if (!w) return;
    run(() => setCommunityWord(w, kind), kind === 'BLOCK' ? `"${w.toLowerCase()}" is now blocked.` : `"${w.toLowerCase()}" is now allowed.`);
    setWord('');
  };

  const test = () =>
    start(async () => {
      try {
        setResult(await checkCommunityText(text));
      } catch (e) {
        toast.error(e instanceof Error ? e.message : 'Could not check the text');
      }
    });

  const chip = (r: CommunityWordRule, tone: 'danger' | 'success') => (
    <span
      key={r.word}
      className="inline-flex items-center gap-1.5 rounded-full border border-zinc-200 bg-white py-1 pl-3 pr-1.5 text-sm dark:border-zinc-700 dark:bg-zinc-900"
    >
      <span className={tone === 'danger' ? 'text-red-700 dark:text-red-400' : 'text-emerald-700 dark:text-emerald-400'}>
        {r.word}
      </span>
      <button
        type="button"
        aria-label={`Remove ${r.word}`}
        disabled={pending}
        onClick={() => run(() => removeCommunityWord(r.word), `"${r.word}" removed from the list.`)}
        className="rounded-full px-1.5 text-zinc-400 hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800"
      >
        ×
      </button>
    </span>
  );

  return (
    <div className="space-y-6">
      <section className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
        <h2 className="text-sm font-medium text-zinc-900 dark:text-zinc-100">Add or clear a word</h2>
        <p className="mt-1 text-xs text-zinc-500">
          One word, letters only. <strong>Block</strong> adds it to the list. <strong>Allow</strong> clears a word the
          list wrongly catches (for example a place name), so it can be posted.
        </p>
        <div className="mt-3 flex flex-wrap items-center gap-2">
          <Input
            className="max-w-xs"
            placeholder="word"
            value={word}
            maxLength={40}
            onChange={(e) => setWord(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && submit('BLOCK')}
          />
          <Button variant="dangerSolid" disabled={pending || !word.trim()} onClick={() => submit('BLOCK')}>
            Block
          </Button>
          <Button disabled={pending || !word.trim()} onClick={() => submit('ALLOW')}>
            Allow
          </Button>
        </div>
      </section>

      <section className="grid gap-4 sm:grid-cols-2">
        <div className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
          <h2 className="flex items-center gap-2 text-sm font-medium text-zinc-900 dark:text-zinc-100">
            Added by admins <Badge tone="danger">{list.added.length}</Badge>
          </h2>
          <div className="mt-3 flex flex-wrap gap-2">
            {list.added.length === 0 ? (
              <p className="text-sm text-zinc-500">Nothing added yet.</p>
            ) : (
              list.added.map((r) => chip(r, 'danger'))
            )}
          </div>
        </div>
        <div className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
          <h2 className="flex items-center gap-2 text-sm font-medium text-zinc-900 dark:text-zinc-100">
            Allowed (cleared) <Badge tone="success">{list.allowed.length}</Badge>
          </h2>
          <div className="mt-3 flex flex-wrap gap-2">
            {list.allowed.length === 0 ? (
              <p className="text-sm text-zinc-500">No built-in word has been cleared.</p>
            ) : (
              list.allowed.map((r) => chip(r, 'success'))
            )}
          </div>
        </div>
      </section>

      <section className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
        <h2 className="text-sm font-medium text-zinc-900 dark:text-zinc-100">Try a piece of text</h2>
        <p className="mt-1 text-xs text-zinc-500">
          Shows what would be blocked, including phone numbers, links, emails and handles. Nothing is posted.
        </p>
        <Textarea
          className="mt-3"
          rows={3}
          placeholder="Type or paste text to check"
          value={text}
          maxLength={2000}
          onChange={(e) => {
            setText(e.target.value);
            setResult(null);
          }}
        />
        <div className="mt-2 flex items-center gap-3">
          <Button disabled={pending || !text.trim()} onClick={test}>
            Check
          </Button>
          {result && (
            <span className="text-sm">
              {result.blockedWords.length === 0 && result.contacts.length === 0 ? (
                <span className="text-emerald-700 dark:text-emerald-400">Allowed. Nothing would be blocked.</span>
              ) : (
                <span className="text-red-700 dark:text-red-400">
                  Blocked:{' '}
                  {[...result.blockedWords.map((w) => `“${w}” (word)`), ...result.contacts.map((c) => `“${c}” (contact detail)`)].join(', ')}
                </span>
              )}
            </span>
          )}
        </div>
      </section>

      <section className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
        <button
          type="button"
          onClick={() => setShowBuiltIn((v) => !v)}
          className="text-sm font-medium text-zinc-900 dark:text-zinc-100"
        >
          Built-in words ({list.builtIn.length}) {showBuiltIn ? '▾' : '▸'}
        </button>
        {showBuiltIn && (
          <p className="mt-3 text-sm text-zinc-600 dark:text-zinc-400">
            {list.builtIn.map((w) => (list.allowed.some((a) => a.word === w) ? `${w} (allowed)` : w)).join(' · ')}
          </p>
        )}
      </section>
    </div>
  );
}
