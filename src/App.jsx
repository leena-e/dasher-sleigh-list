import { useEffect, useState } from "react";
import { API_URL, BANNER, TEAM, SAMPLE_GIFTS } from "./config.js";

const BUILD_ID = import.meta.env.VITE_BUILD_ID || "local";

// The API may answer with a plain array, or with { body: [...] }.
function toGiftArray(data) {
  let payload = data;
  if (payload && !Array.isArray(payload) && payload.body !== undefined) payload = payload.body;
  if (typeof payload === "string") payload = JSON.parse(payload);
  if (!Array.isArray(payload)) throw new Error("The API answered, but not with a JSON array of gifts.");
  return payload.map((g, i) => ({
    id: g.id ?? i + 1,
    gift: g.gift ?? g.name ?? "Mystery gift",
    for: g.for ?? g.username ?? "someone nice",
    loaded: Boolean(g.loaded),
  }));
}

export default function App() {
  const [gifts, setGifts] = useState(API_URL ? [] : SAMPLE_GIFTS);
  const [source, setSource] = useState(API_URL ? "loading" : "sample");
  const [error, setError] = useState("");
  const [gift, setGift] = useState("");
  const [who, setWho] = useState("");
  const [elf, setElf] = useState(null);
  const [bells, setBells] = useState(0);

  useEffect(() => {
    if (!API_URL) return;
    fetch(API_URL)
      .then((res) => {
        if (!res.ok) throw new Error(`The API answered with HTTP ${res.status}.`);
        return res.json();
      })
      .then((data) => {
        setGifts(toGiftArray(data));
        setSource("api");
      })
      .catch((err) => {
        setError(String(err.message || err));
        setSource("error");
      });
  }, []);

  // Each container writes its own /elf.json at startup, so this tells us
  // which copy of the app answered the request.
  useEffect(() => {
    fetch(`elf.json?bell=${bells}`, { cache: "no-store" })
      .then((res) => (res.ok ? res.json() : null))
      .then(setElf)
      .catch(() => setElf(null));
  }, [bells]);

  function addGift(event) {
    event.preventDefault();
    if (!gift.trim()) return;
    setGifts([...gifts, { id: Date.now(), gift: gift.trim(), for: who.trim() || "someone nice", loaded: false }]);
    setGift("");
    setWho("");
  }

  const toggle = (id) => setGifts(gifts.map((g) => (g.id === id ? { ...g, loaded: !g.loaded } : g)));
  const remove = (id) => setGifts(gifts.filter((g) => g.id !== id));
  const loadedCount = gifts.filter((g) => g.loaded).length;
  const percent = gifts.length ? Math.round((loadedCount / gifts.length) * 100) : 0;

  return (
    <div className="page">
      <div className="lights" aria-hidden="true">
        {Array.from({ length: 24 }, (_, i) => (
          <span key={i} />
        ))}
      </div>

      <main className="card">
        <p className="team">{TEAM}</p>
        <h1>
          <span aria-hidden="true">🛷</span> Santa's Sleigh List
        </h1>
        <p className="banner" data-testid="banner">{BANNER}</p>

        <div className={`source source-${source}`} data-testid="source">
          {source === "sample" && <>📦 Showing built-in sample gifts (no API configured yet)</>}
          {source === "loading" && <>⏳ Calling the North Pole API…</>}
          {source === "api" && <>📡 Loaded {gifts.length} gifts from the North Pole API</>}
          {source === "error" && (
            <>
              🚨 Could not load gifts from the API. {error}
              <small>Open your browser's DevTools (F12) → Console and Network tabs for the real story.</small>
            </>
          )}
        </div>

        <div className="progress" role="progressbar" aria-valuenow={percent} aria-valuemin={0} aria-valuemax={100}>
          <div className="progress-bar" style={{ width: `${percent}%` }} />
          <span>
            {loadedCount} of {gifts.length} gifts on the sleigh
          </span>
        </div>

        <form className="add" onSubmit={addGift}>
          <input value={gift} onChange={(e) => setGift(e.target.value)} placeholder="Gift (e.g. Snow globe)" aria-label="Gift" />
          <input value={who} onChange={(e) => setWho(e.target.value)} placeholder="For (e.g. Sam)" aria-label="For" />
          <button type="submit">Add 🎁</button>
        </form>

        <ul className="gifts">
          {gifts.map((g) => (
            <li key={g.id} className={g.loaded ? "loaded" : ""}>
              <label>
                <input type="checkbox" checked={g.loaded} onChange={() => toggle(g.id)} />
                <span className="gift-name">{g.gift}</span>
                <span className="gift-for">for {g.for}</span>
              </label>
              <button className="remove" onClick={() => remove(g.id)} aria-label={`Remove ${g.gift}`}>
                ✕
              </button>
            </li>
          ))}
          {gifts.length === 0 && source !== "loading" && <li className="empty">The sleigh is empty. Add a gift!</li>}
        </ul>
      </main>

      <footer className="elf">
        <div data-testid="elf">
          {elf ? (
            <>
              🧝 Served by elf <code>{elf.elf}</code>
              {elf.zone && elf.zone !== "unknown" ? (
                <>
                  {" "}
                  in <code>{elf.zone}</code>
                </>
              ) : null}
              {elf.runtime ? <> on {elf.runtime}</> : null}
            </>
          ) : (
            <>🧝 Served by a local dev server (no container)</>
          )}
        </div>
        <button onClick={() => setBells(bells + 1)}>🔔 Ring the bell (ask again)</button>
        <div className="build">
          build <code data-testid="build">{BUILD_ID}</code>
        </div>
      </footer>
    </div>
  );
}
