# Harry Sharpe's "70% Win Rate" Two-Candle Strategy: Coded & Backtested

**Free MT5 Expert Advisor by [Backtest the Hype](https://www.youtube.com/@backtestthehype)**

I coded the two-candle strategy Harry Sharpe explains in his IQCapital interview and tested it from January 2020 to November 2026 on real bid and ask prices, spread paid on every trade, $1,000 risk per trade. His rules lose. His own public journal wins. The video explains why.

🔬 **Test any strategy before you trade it:** https://backtestthehype.com
💬 **Telegram:** https://t.me/morbillzcapitalfx
🎥 **Original interview (IQCapital):** https://youtu.be/Rk2G9E7axXw

> The strategy idea belongs to Harry Sharpe. The code, the exact definitions and the backtests are by Backtest the Hype. This is our mechanical reading of what he says in the interview and his guide, not his official rules. His live trading uses things we can't code (higher-timeframe levels, break-evens, partial closes). For education only, not financial advice.

---

## What's in this repo

| File | What it is |
|---|---|
| `BTH_HarrySharpe_TwoCandles_EA.mq5` | The MetaTrader 5 Expert Advisor. Version 1 = Slow (the interview), Version 2 = Fast (the "any beginner" version). |

## The two candles (the bias)

The previous **daily** candle and the last closed **4-hour** candle before the session.
Both green = buys only. Both red = sells only. If they don't agree: Slow = no trade, Fast = both ways allowed.

**What we found:** when both candles agreed, the session closed in that direction **47–52%** of the time on gold, GBPJPY, the DAX, the Nasdaq and GBPUSD. A coin flip.

## Version 1: SLOW (the interview, word for word)

Nasdaq, 15-minute chart, New York open.

1. **Story:** both candles agree (see above).
2. **Zone:** 2+ candles go against the bias. The range is marked on the candle **bodies**.
3. **Strat:** a strong candle (body ≥ 50% of its range) closes through the range. The next candle shows a wick, then a candle dips under the previous low with a bottom wick ("the spring"). Buy stop at the highest high since the breakout.
4. **Stop:** below the breakout candle. **Target:** 1:1.

**Our calls** (the interview doesn't pin these down): range = latest run of 2+ opposite candles inside the 8 candles before the breakout; breakout closes 09:30–11:00 New York; dip within 3 candles; order lives 4 candles; orders expire 12:00 NY; everything closed by 16:00 NY; stop at least 5% of the 14-day average daily range; max 2 trades a day, one at a time.

## Version 2: FAST (the "any beginner" version)

Same idea, looser: London **and** New York, mixed bias = both ways, any small range (most recent with-trend + against-trend pair in the last 24 candles, on bodies), a weaker breakout candle (body ≥ 30%) with any liquidity grab in the last 6 candles, plus his pullback setup (a push to a 6-candle high, 1–4 pullback candles, then a with-trend candle). Buy stop at the signal candle, live 3 candles, 1:1, max 2 trades per session.

## Results (Jan 2020 – Nov 2026, real bid/ask, spread paid, $1,000 a trade)

| | Result |
|---|---|
| Slow, Nasdaq | 61 trades in nearly 7 years, **42.6%** win rate, **−$6,600**. $100K prop firm challenge: still in **Phase 1** after nearly 7 years. |
| Fast, 5 markets (gold, GBPJPY, DAX, Nasdaq, GBPUSD) | ~700 trades a year per market, **45–47%** win rate, **lost on all 5 markets**. |
| His own public journal (378 trades) | Says 71%, but leaves the 115 break-evens out. Count them: **49%**. Put through the same prop firm challenge, it passes both phases with 19 payouts. |

These numbers come from our own tick-data engine (same rules). In MT5 your numbers will move a little with your broker's prices, spread and server time.

## How to run it

1. In MetaTrader 5: **File → Open Data Folder → MQL5 → Experts**. Put the `.mq5` file there.
2. Open **MetaEditor**, open the file, press **Compile**.
3. **Strategy Tester:** pick the EA, symbol **USTEC / NAS100** (Version 1) or any of the 5 markets (Version 2), timeframe **M15**, model **Every tick based on real ticks**.
4. Change **TEST VERSION** (1 or 2). Set **server time minus New York** for your broker (7 for most GMT+2/+3 brokers).

Want to change a rule without coding? Paste the video link at **[backtestthehype.com](https://backtestthehype.com)** and twist it your way.

---

*Past results do not guarantee future returns. Test on a demo account first.*
