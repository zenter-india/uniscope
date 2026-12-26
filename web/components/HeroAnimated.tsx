"use client";

import Image from "next/image";
import { useCallback, useEffect, useRef, useState, type CSSProperties } from "react";
import "./hero-animated.css";

/**
 * The first screen of the home page: one pinned scene that opens on the
 * worried student's questions and, after a small scroll, turns into the
 * smiling student's answers from mentors. It replaces the two flat pictures
 * (the old HeroCold and HeroWarm) whose words were baked into the image, so the words
 * here are real text: searchable, readable on a phone and easy to change.
 *
 * Ported from the saved mockup (rebranding/hero-animated-mockup-v5.html,
 * "Fade" look). The scene is plain CSS animation, with no animation library.
 * The only script is the scene switch, a gentle pointer drift (desktop only)
 * and a few one-off flourishes; all of it pauses while the scene is off screen.
 */

type Scene = "" | "q" | "a";
type Tail = "r" | "rm" | "l" | "lm" | "d";
type IconName = "cap" | "mag" | "chat" | "shield" | "book" | "brief" | "sun" | "flask" | "coffee" | "users" | "bulb";

/** Sets CSS custom properties from a plain object. */
const vars = (o: Record<string, string | number>) => o as CSSProperties;

/** Cloud colours: mint, blue, gold. `grad` is a gradient defined once below. */
const PALETTES = [
  { grad: "ha-gm", shade: "#8FD1B8", glow: "rgba(0,167,122,.34)", accent: "#008663" },
  { grad: "ha-gb", shade: "#93AEDD", glow: "rgba(43,95,217,.32)", accent: "#2B5FD9" },
  { grad: "ha-gg", shade: "#EAB867", glow: "rgba(242,170,40,.38)", accent: "#B4741A" },
] as const;

type Item = {
  question: string;
  /** Where the question cloud sits, then the answer card (percent of the stage). */
  qx: number;
  qy: number;
  ax: number;
  ay: number;
  pal: 0 | 1 | 2;
  /** 1 to 6 for the six mentor photos; 0 for the question with no answer card. */
  mentor: number;
  answer: string;
  rating: string;
  tail: Tail;
  icon: IconName;
  /** How far the cloud drifts with the pointer. */
  pf: number;
};

// The words and ratings are the ones the old picture showed, unchanged.
const ITEMS: Item[] = [
  { question: "How’s the curriculum?", qx: 19, qy: 38, ax: 15.5, ay: 30, pal: 0, mentor: 1, answer: "The curriculum is industry-focused and updated regularly. Lots of practical exposure from 2nd year!", rating: "5.0", tail: "r", icon: "book", pf: 1.2 },
  { question: "Is there any toxicity?", qx: 12, qy: 58, ax: 15.5, ay: 57, pal: 1, mentor: 2, answer: "Toxicity is minimal. The seniors are supportive and there’s a healthy peer culture.", rating: "4.9", tail: "r", icon: "shield", pf: 0.9 },
  { question: "How’s the placement support?", qx: 19, qy: 77, ax: 15.5, ay: 84, pal: 2, mentor: 3, answer: "Placements are good. Many get placed through internships and company visits.", rating: "5.0", tail: "rm", icon: "brief", pf: 1.4 },
  { question: "How’s the climate over there?", qx: 81, qy: 38, ax: 84.5, ay: 30, pal: 1, mentor: 4, answer: "The weather is pleasant most of the year. You’ll love the campus environment!", rating: "4.8", tail: "l", icon: "sun", pf: 1.2 },
  { question: "How’s the hands-on experience?", qx: 86.5, qy: 58, ax: 84.5, ay: 57, pal: 2, mentor: 5, answer: "Hands-on learning is excellent. Labs, workshops and live projects every semester.", rating: "5.0", tail: "l", icon: "flask", pf: 0.9 },
  { question: "How’s life outside the college?", qx: 81, qy: 77, ax: 84.5, ay: 84, pal: 0, mentor: 6, answer: "Life outside college is vibrant! Cafes, clubs, events and lots of places to explore.", rating: "4.9", tail: "lm", icon: "coffee", pf: 1.4 },
  { question: "Will I fit in there?", qx: 50, qy: 32, ax: 50, ay: 32, pal: 1, mentor: 0, answer: "", rating: "", tail: "d", icon: "users", pf: 0.6 },
];

/** On a phone the scene is two columns of three, with the student underneath.
 * Per item, in percent of the stage: question x, question y, answer x, answer y.
 * The answers scene is taller than the questions scene, so its y values are
 * measured against that taller box. The last question has no phone spot (hidden). */
const PHONE_POS: [number, number, number, number][] = [
  [24, 26.5, 25, 23.9],
  [24, 41.2, 25, 43.2],
  [24, 55.9, 25, 62.6],
  [76, 26.5, 75, 23.9],
  [76, 41.2, 75, 43.2],
  [76, 55.9, 75, 62.6],
  [50, 26.5, 50, 23.9],
];

/** Small icons floating in the background: icon, left %, top %, drift. */
const BACKDROP: [IconName, number, number, number][] = [
  ["cap", 4, 4, 0.8],
  ["mag", 94, 4, 1.2],
  ["bulb", 31, 25, 1.4],
  ["book", 68, 25, 0.9],
  ["chat", 3, 50, 1.1],
  ["shield", 95, 50, 0.7],
];

/** Twinkling stars. Fixed seed, so the server and the browser draw the same ones. */
const STARS = (() => {
  let s = 7;
  const r = () => {
    s = (s * 9301 + 49297) % 233280;
    return s / 233280;
  };
  return Array.from({ length: 46 }, () => {
    const size = 1 + r() * 2.2;
    const left = r() * 100;
    const top = r() * 100;
    const td = 2.5 + r() * 4;
    const dl = r() * 6;
    return { left: left.toFixed(1), top: top.toFixed(1), size: size.toFixed(1), td: td.toFixed(1), dl: dl.toFixed(1) };
  });
})();

/** The dotted line from each answer card down to the student. */
const LINKS = ITEMS.filter((t) => t.mentor).map((t, i) => {
  const fromLeft = t.tail.startsWith("r");
  const x1 = (fromLeft ? t.ax + 11 : t.ax - 11) * 12;
  const y1 = t.ay * 10;
  const x2 = (fromLeft ? 41 : 59) * 12;
  const y2 = 640;
  const dx = (x2 - x1) * 0.5;
  const d = `M${x1.toFixed(0)} ${y1.toFixed(0)} C${(x1 + dx).toFixed(0)} ${y1.toFixed(0)} ${(x2 - dx).toFixed(0)} ${y2} ${x2} ${y2}`;
  return { d, dur: (2.6 + i * 0.25).toFixed(2), begin: (i * 0.45).toFixed(2) };
});

// Cloud outlines (220 wide), the soft light patches and the shadow under them.
const Q_SHAPE = { rect: [18, 52, 184, 82, 41], circles: [[68, 56, 36], [116, 44, 44], [164, 62, 32], [72, 128, 17], [148, 126, 18]] };
const A_SHAPE = { rect: [14, 44, 192, 118, 38], circles: [[60, 52, 28], [110, 36, 36], [164, 52, 28], [22, 104, 20], [198, 100, 20], [68, 160, 14], [154, 158, 16]] };
const Q_LIGHT = [[58, 44, 15], [106, 30, 19], [154, 50, 13]];
const A_LIGHT = [[50, 46, 13], [104, 24, 17], [158, 46, 12], [20, 96, 9]];

function Icon({ name }: { name: IconName }) {
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true">
      {name === "cap" && <path d="M12 4 2 9l10 5 10-5-10-5zM6 12v4c0 1.5 3 3 6 3s6-1.5 6-3v-4" />}
      {name === "mag" && (
        <>
          <circle cx="10.5" cy="10.5" r="6.5" />
          <path d="M15.5 15.5 21 21" />
        </>
      )}
      {name === "chat" && <path d="M4 5h16v11H9l-5 4V5z" />}
      {name === "shield" && <path d="M12 3 4 6v6c0 4.5 3.2 8 8 9 4.8-1 8-4.5 8-9V6l-8-3zM8.5 12l2.5 2.5 5-5" />}
      {name === "book" && <path d="M4 5.5C4 4.7 4.7 4 5.5 4H11v15H5.5C4.7 19 4 18.3 4 17.5v-12zM20 5.5c0-.8-.7-1.5-1.5-1.5H13v15h5.5c.8 0 1.5-.7 1.5-1.5v-12z" />}
      {name === "brief" && (
        <>
          <rect x="3" y="7" width="18" height="12" rx="2" />
          <path d="M9 7V5.5C9 4.7 9.7 4 10.5 4h3c.8 0 1.5.7 1.5 1.5V7M3 12.5h18" />
        </>
      )}
      {name === "sun" && (
        <>
          <circle cx="12" cy="12" r="4" />
          <path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M5.6 18.4 7 17M17 7l1.4-1.4" />
        </>
      )}
      {name === "flask" && <path d="M9 3h6M10 3v6l-5 9c-.6 1.1.2 2.5 1.5 2.5h11c1.3 0 2.1-1.4 1.5-2.5l-5-9V3M8 15h8" />}
      {name === "coffee" && <path d="M4 8h12v6a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V8zM16 9h2a2.5 2.5 0 0 1 0 5h-2M7 3v2M11 3v2" />}
      {name === "users" && (
        <>
          <circle cx="9" cy="8" r="3.2" />
          <path d="M3 20c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5M16 5.2a3.2 3.2 0 0 1 0 5.6M18 14.8c1.8.7 3 2.4 3 5.2" />
        </>
      )}
      {name === "bulb" && <path d="M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 10.9c.6.5 1 1.2 1 2V16h5v-.1c0-.8.4-1.5 1-2A6 6 0 0 0 12 3z" />}
    </svg>
  );
}

/** Each word fades in on its own, one after another. */
function Words({ text, from = 0 }: { text: string; from?: number }) {
  return (
    <>
      {text.split(" ").map((w, k) => (
        <span key={k}>
          {k > 0 ? " " : null}
          <span className="ha-w" style={vars({ "--k": from + k })}>
            {w}
          </span>
        </span>
      ))}
    </>
  );
}

function Circles({ list }: { list: number[][] }) {
  return (
    <>
      {list.map((c, k) => (
        <circle key={k} cx={c[0]} cy={c[1]} r={c[2]} />
      ))}
    </>
  );
}

function Outline({ shape }: { shape: typeof Q_SHAPE }) {
  const [x, y, w, h, rx] = shape.rect;
  return (
    <>
      <rect x={x} y={y} width={w} height={h} rx={rx} />
      <Circles list={shape.circles} />
    </>
  );
}

/** One cloud: glow, shadow, shaded outline, then the content on top. */
function Face({
  kind,
  id,
  n,
  pal,
  pf,
  tail,
  extra,
  children,
}: {
  kind: "fq" | "fa";
  id: string;
  n: number;
  pal: (typeof PALETTES)[number];
  pf: number;
  tail: Tail;
  extra: React.ReactNode;
  children: React.ReactNode;
}) {
  const isQ = kind === "fq";
  const shape = isQ ? Q_SHAPE : A_SHAPE;
  return (
    <div className="ha-px" style={vars({ "--pf": pf })}>
      <div className={`ha-fc ha-${kind}`} style={vars({ "--del": `-${(n * 0.9).toFixed(1)}s`, "--dur": `${5 + (n % 3)}s` })}>
        <i className="ha-glow" />
        <i className="ha-sh2" />
        <div className="ha-cloud">
          <svg className="ha-shape" viewBox={`0 0 220 ${isQ ? 150 : 176}`} aria-hidden="true">
            <defs>
              <g id={`ha-s-${id}`}>
                <Outline shape={shape} />
              </g>
              <clipPath id={`ha-c-${id}`}>
                <use href={`#ha-s-${id}`} />
              </clipPath>
            </defs>
            <use href={`#ha-s-${id}`} fill={`url(#${pal.grad})`} />
            <g clipPath={`url(#ha-c-${id})`}>
              <g filter="url(#ha-fb)">
                <g fill="#fff" opacity=".9">
                  <Circles list={isQ ? Q_LIGHT : A_LIGHT} />
                </g>
                <g fill={pal.shade} opacity=".4">
                  {isQ ? <ellipse cx="110" cy="130" rx="94" ry="18" /> : (
                    <>
                      <ellipse cx="110" cy="168" rx="100" ry="19" />
                      <circle cx="200" cy="112" r="14" />
                    </>
                  )}
                </g>
              </g>
              <rect className="ha-shine" x="-70" y="-20" width="46" height="260" fill="rgba(255,255,255,.55)" />
            </g>
          </svg>
          {extra}
          <div className="ha-inner">{children}</div>
          <span className={`ha-tail ha-t${tail}`}>
            <i />
            <i />
            <i />
          </span>
        </div>
      </div>
    </div>
  );
}

const TON = 70; // scroll (px) past which the answers arrive
const TOFF = 20; // scroll back to under this and the questions return
const PHONE = "(max-width: 700px)";

export function HeroAnimated() {
  const heroRef = useRef<HTMLElement>(null);
  const stageRef = useRef<HTMLDivElement>(null);
  const manRef = useRef<HTMLDivElement>(null);
  const shockRef = useRef<HTMLDivElement>(null);
  const symbolsRef = useRef<HTMLDivElement>(null);
  const burstRef = useRef<HTMLDivElement>(null);
  const sceneRef = useRef<Scene>("");
  const [scene, setScene] = useState<Scene>("");

  const go = useCallback((next: Scene) => {
    if (sceneRef.current === next) return;
    sceneRef.current = next;
    setScene(next);
  }, []);

  /** Pixels scrolled since the scene pinned under the site's top bar. */
  const scrolledPast = useCallback(() => {
    const hero = heroRef.current;
    if (!hero) return 0;
    const nav = parseFloat(getComputedStyle(hero).getPropertyValue("--ha-nav")) || 0;
    return Math.max(0, nav - hero.getBoundingClientRect().top);
  }, []);

  // Measure the site's sticky top bar, so the scene pins right under it.
  useEffect(() => {
    const hero = heroRef.current;
    if (!hero) return;
    const measure = () => {
      const nav = document.querySelector("nav");
      if (nav) hero.style.setProperty("--ha-nav", `${nav.getBoundingClientRect().height}px`);
    };
    measure();
    window.addEventListener("resize", measure);
    return () => window.removeEventListener("resize", measure);
  }, []);

  // Open on the questions, or on the answers if the page was already scrolled.
  useEffect(() => {
    const t = setTimeout(() => go(scrolledPast() > TON && !window.matchMedia(PHONE).matches ? "a" : "q"), 200);
    return () => clearTimeout(t);
  }, [go, scrolledPast]);

  // A small scroll turns the questions into answers, and back again.
  useEffect(() => {
    const stage = stageRef.current;
    if (!stage) return;
    const phone = window.matchMedia(PHONE);
    let queued = false;
    const update = () => {
      queued = false;
      if (phone.matches) return; // on a phone the buttons switch the scene
      const y = scrolledPast();
      stage.style.setProperty("--p", Math.min(1, y / TON).toFixed(3));
      if (sceneRef.current === "q" && y > TON) go("a");
      else if (sceneRef.current === "a" && y < TOFF) go("q");
    };
    const onScroll = () => {
      if (!queued) {
        queued = true;
        requestAnimationFrame(update);
      }
    };
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, [go, scrolledPast]);

  // Animate only while the scene is on screen; drift gently with the pointer
  // (mouse or trackpad only, and not for people who asked for less motion).
  useEffect(() => {
    const hero = heroRef.current;
    const stage = stageRef.current;
    if (!hero || !stage) return;
    const drift = window.matchMedia("(pointer: fine)").matches && !window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let live = false;
    let raf = 0;
    let mx = 0;
    let my = 0;
    let tx = 0;
    let ty = 0;
    let lastMove = -9999;

    const onMove = (e: PointerEvent) => {
      const r = stage.getBoundingClientRect();
      tx = Math.max(-1.4, Math.min(1.4, ((e.clientX - r.left) / r.width - 0.5) * 2));
      ty = Math.max(-1.4, Math.min(1.4, ((e.clientY - r.top) / r.height - 0.5) * 2));
      lastMove = performance.now();
    };
    const tick = (t: number) => {
      if (!live) {
        raf = 0;
        return;
      }
      if (t - lastMove > 2500) {
        tx = Math.sin(t / 2300) * 0.55;
        ty = Math.cos(t / 3100) * 0.4;
      }
      mx += (tx - mx) * 0.06;
      my += (ty - my) * 0.06;
      stage.style.setProperty("--mx", mx.toFixed(3));
      stage.style.setProperty("--my", my.toFixed(3));
      stage.style.setProperty("--lx", `${(50 + mx * 40).toFixed(1)}%`);
      stage.style.setProperty("--ly", `${(56 + my * 30).toFixed(1)}%`);
      raf = requestAnimationFrame(tick);
    };

    const observer = new IntersectionObserver(([entry]) => {
      live = entry.isIntersecting;
      hero.dataset.live = live ? "1" : "0";
      if (live && drift && !raf) raf = requestAnimationFrame(tick);
    });
    observer.observe(hero);
    if (drift) hero.addEventListener("pointermove", onMove);
    return () => {
      observer.disconnect();
      hero.removeEventListener("pointermove", onMove);
      cancelAnimationFrame(raf);
    };
  }, []);

  // Each time the scene changes: a nod from the student, rising symbols, and
  // (for the answers) a count-up of the ratings and a burst of sparkles.
  useEffect(() => {
    if (!scene) return;
    const man = manRef.current;
    const symbols = symbolsRef.current;
    const burst = burstRef.current;
    const shock = shockRef.current;
    const stage = stageRef.current;
    if (!man || !symbols || !burst || !shock || !stage) return;
    const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const timers: ReturnType<typeof setTimeout>[] = [];
    const frames: number[] = [];

    symbols.replaceChildren();
    if (!calm) {
      man.classList.remove("ha-pulse");
      void man.offsetWidth;
      man.classList.add("ha-pulse");
      timers.push(setTimeout(() => man.classList.remove("ha-pulse"), 1200));

      const symbol = scene === "q" ? "?" : "✦";
      for (let k = 0; k < 11; k++) {
        const el = document.createElement("i");
        el.className = "ha-pt";
        el.style.cssText = `--x:${(40 + Math.random() * 20).toFixed(1)}%;--d:-${(Math.random() * 9).toFixed(1)}s;--dur:${(6 + Math.random() * 4).toFixed(1)}s;--dx:${((Math.random() - 0.5) * 26).toFixed(1)}cqw;font-size:${(1.5 + Math.random() * 1.7).toFixed(1)}cqw`;
        el.textContent = symbol;
        symbols.appendChild(el);
      }
    }

    if (scene === "a" && !calm) {
      stage.querySelectorAll<HTMLElement>(".ha-num").forEach((n) => {
        const target = parseFloat(n.dataset.v ?? "0");
        let t0: number | null = null;
        const step = (t: number) => {
          if (t0 === null) t0 = t;
          const k = Math.min(1, (t - t0 - 1900) / 900);
          n.textContent = (Math.max(0, k) * target).toFixed(1);
          if (k < 1) frames.push(requestAnimationFrame(step));
        };
        n.textContent = "0.0";
        frames.push(requestAnimationFrame(step));
      });
      timers.push(
        setTimeout(() => {
          const colours = ["#F2B33D", "#00A77A", "#6FB7FF", "#FF8A5B", "#B7A6FF"];
          for (let k = 0; k < 24; k++) {
            const a = Math.random() * 6.283;
            const r = 16 + Math.random() * 28;
            const el = document.createElement("span");
            el.className = "ha-bu";
            el.style.cssText = `--dx:${(Math.cos(a) * r).toFixed(1)}cqw;--dy:${(Math.sin(a) * r * 0.8).toFixed(1)}cqw;color:${colours[k % 5]};font-size:${(1.4 + Math.random() * 1.5).toFixed(1)}cqw`;
            el.textContent = k % 2 ? "✦" : "●";
            burst.appendChild(el);
          }
          timers.push(setTimeout(() => burst.replaceChildren(), 1200));
        }, 800),
      );
      shock.classList.remove("ha-go");
      void shock.offsetWidth;
      shock.classList.add("ha-go");
    }

    return () => {
      timers.forEach(clearTimeout);
      frames.forEach(cancelAnimationFrame);
    };
  }, [scene]);

  /** The Questions / Answers buttons. On a big screen they scroll to the right spot. */
  const jump = (to: "q" | "a") => {
    if (window.matchMedia(PHONE).matches) {
      go(to);
      return;
    }
    const hero = heroRef.current;
    if (!hero) return;
    const nav = parseFloat(getComputedStyle(hero).getPropertyValue("--ha-nav")) || 0;
    const base = window.scrollY + hero.getBoundingClientRect().top - nav;
    const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    window.scrollTo({ top: base + (to === "a" ? 150 : 0), behavior: calm ? "auto" : "smooth" });
  };

  return (
    <section ref={heroRef} className="ha-root ha-hero" data-live="1" aria-label="Questions students ask, and answers from mentors">
      {/* Shared paints for the clouds, drawn once. */}
      <svg width="0" height="0" style={{ position: "absolute" }} aria-hidden="true">
        <defs>
          <filter id="ha-fb" x="-20%" y="-20%" width="140%" height="140%">
            <feGaussianBlur stdDeviation="5" />
          </filter>
          <linearGradient id="ha-gm" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stopColor="#FFFFFF" />
            <stop offset=".5" stopColor="#EAF8F1" />
            <stop offset="1" stopColor="#BFE5D3" />
          </linearGradient>
          <linearGradient id="ha-gb" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stopColor="#FFFFFF" />
            <stop offset=".5" stopColor="#EDF3FF" />
            <stop offset="1" stopColor="#BFD1F2" />
          </linearGradient>
          <linearGradient id="ha-gg" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stopColor="#FFFFFF" />
            <stop offset=".5" stopColor="#FFF5DE" />
            <stop offset="1" stopColor="#F7DCA6" />
          </linearGradient>
        </defs>
      </svg>

      {/* Without JavaScript nothing can switch the scene, so show the questions as a still picture. */}
      <noscript>
        <style>{`.ha-tq,.ha-man,.ha-m1,.ha-fq,.ha-hint{opacity:1!important;scale:1!important}.ha-w{opacity:1!important;transform:none!important;filter:none!important}.ha-tp{left:var(--qx)!important;top:var(--qy)!important}.ha-switch{display:none}`}</style>
      </noscript>

      <div className="ha-pin">
        <p className="ha-quote">
          &ldquo;The best people to help you choose a college are the people who are already studying there.&rdquo;
        </p>

        <div className="ha-switch" role="group" aria-label="Show the questions or the answers">
          <button type="button" aria-pressed={scene !== "a"} onClick={() => jump("q")}>
            Questions
          </button>
          <button type="button" aria-pressed={scene === "a"} onClick={() => jump("a")}>
            Answers
          </button>
        </div>

        <div className="ha-bgfx" aria-hidden="true">
          <i className="ha-au ha-au1" />
          <i className="ha-au ha-au2" />
          <i className="ha-au ha-au3" />
          <div className="ha-stars">
            {STARS.map((s, k) => (
              <i key={k} className="ha-star" style={vars({ left: `${s.left}%`, top: `${s.top}%`, width: `${s.size}px`, height: `${s.size}px`, "--td": `${s.td}s`, "--dl": `-${s.dl}s` })} />
            ))}
          </div>
        </div>

        <div className="ha-wrap">
          <div ref={stageRef} className="ha-stage" data-ha={scene}>
            <div className="ha-floor" />
            <div className="ha-lamp" />
            <div className="ha-spot" />
            <div className="ha-rip" />
            <div className="ha-rip ha-r2" />
            <div className="ha-rip ha-r3" />
            <svg className="ha-links" viewBox="0 0 1200 1000" preserveAspectRatio="none" aria-hidden="true">
              {LINKS.map((l, k) => (
                <g key={k}>
                  <path className="ha-ln" d={l.d} />
                  <circle className="ha-lc" r="5">
                    <animateMotion dur={`${l.dur}s`} begin={`${l.begin}s`} repeatCount="indefinite" path={l.d} />
                  </circle>
                </g>
              ))}
            </svg>
            <div aria-hidden="true">
              {BACKDROP.map(([name, left, top, pf], k) => (
                <span key={name} className="ha-dd" style={vars({ left: `${left}%`, top: `${top}%`, "--pf": pf, animationDelay: `-${k * 1.5}s` })}>
                  <Icon name={name} />
                </span>
              ))}
            </div>
            <div ref={symbolsRef} className="ha-ptc" aria-hidden="true" />
            <div className="ha-cool" />
            <div className="ha-warm" />
            <div className="ha-chg" />
            <div ref={shockRef} className="ha-shock" />

            <div ref={manRef} className="ha-man">
              <Image className="ha-m1" src="/hero/man-worried.webp" alt="A worried student" fill priority unoptimized sizes="(max-width: 700px) 52vw, 36vw" />
              <Image className="ha-m2" src="/hero/man-smiling.webp" alt="A smiling student" fill unoptimized sizes="(max-width: 700px) 52vw, 36vw" />
            </div>
            <div className="ha-base ha-b-fade" />

            <div className="ha-ttl ha-tq">
              <h1>
                <Words text="Too many questions" />
                <br />
                <span className="ha-acc">
                  <Words text="before the right decision?" from={3} />
                </span>
              </h1>
              <p>
                <Words text="You’re not alone." from={7} />
              </p>
            </div>
            <div className="ha-ttl ha-ta">
              <h2>
                <Words text="Get real answers" />
                <br />
                <span className="ha-acc">
                  <Words text="from real people." from={3} />
                </span>
              </h2>
              <p>
                <Words text="Connect with verified students & alumni." from={6} />
                <br />
                <Words text="Make confident choices." from={12} />
              </p>
            </div>

            <div className="ha-tps">
              {ITEMS.map((t, i) => {
                const pal = PALETTES[t.pal];
                return (
                  <div
                    key={t.question}
                    className={`ha-tp${t.mentor ? "" : " ha-tp-last"}`}
                    style={vars({ "--qx": `${t.qx}%`, "--qy": `${t.qy}%`, "--ax": `${t.ax}%`, "--ay": `${t.ay}%`, "--pqx": `${PHONE_POS[i][0]}%`, "--pqy": `${PHONE_POS[i][1]}%`, "--pax": `${PHONE_POS[i][2]}%`, "--pay": `${PHONE_POS[i][3]}%`, "--i": i, "--hc": pal.glow, "--ac": pal.accent })}
                  >
                    <Face
                      kind="fq"
                      id={`q${i}`}
                      n={i}
                      pal={pal}
                      pf={t.pf}
                      tail={t.tail}
                      extra={
                        <>
                          <b className="ha-qm" aria-hidden="true">?</b>
                          <span className="ha-bdg">
                            <Icon name={t.icon} />
                          </span>
                        </>
                      }
                    >
                      <div>
                        <Words text={t.question} />
                      </div>
                    </Face>
                    {t.mentor ? (
                      <Face
                        kind="fa"
                        id={`a${i}`}
                        n={i}
                        pal={pal}
                        pf={t.pf}
                        tail={t.tail}
                        extra={
                          <>
                            <span className="ha-av" style={{ backgroundImage: `url(/hero/mentor-${t.mentor}.webp)` }}>
                              <i className="ha-vb">
                                <svg viewBox="0 0 24 24" aria-hidden="true">
                                  <path d="M5 12.5l4.5 4.5L19 7.5" />
                                </svg>
                              </i>
                            </span>
                            <div className="ha-rt ha-rtb">
                              <span aria-hidden="true">
                                {[0, 1, 2, 3, 4].map((s) => (
                                  <span key={s} className="ha-st" style={vars({ "--s": s })}>
                                    ★
                                  </span>
                                ))}
                              </span>
                              <b className="ha-num" data-v={t.rating}>
                                {t.rating}
                              </b>
                            </div>
                          </>
                        }
                      >
                        <span className="ha-nm">Mentor {t.mentor}</span>
                        <div className="ha-dots" aria-hidden="true">
                          <i />
                          <i />
                          <i />
                        </div>
                        <div className="ha-tx">
                          <Words text={t.answer} />
                        </div>
                      </Face>
                    ) : null}
                  </div>
                );
              })}
            </div>

            <div ref={burstRef} aria-hidden="true" />
            <div className="ha-hint" aria-hidden="true">
              <span className="ha-hm" />
              <span className="ha-hs">
                <b className="ha-hq">
                  Scroll down a little for the answers <i className="ha-har">↓</i>
                </b>
                <b className="ha-ha">
                  Keep scrolling <i className="ha-har">↓</i>
                </b>
              </span>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
