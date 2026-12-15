'use strict';

// Pure Ludo rules engine for the Ludo Room server.
//
// This is a line-for-line mirror of `app/lib/game/ludo_engine.dart`. The server
// is authoritative for online games; the Dart copy powers offline games and the
// unit tests. Keep both files in sync when the rules change.
//
// Position model (per token):
//   -1      -> in the base (yard)
//   0..50   -> steps travelled on the 52 cell ring, relative to own start
//   51..55  -> the five home-column cells
//   56      -> home (finished)

const kRingLength = 52;
const kHomeStep = 56;
const kFirstHomeStep = 51;
const kTokensPerPlayer = 4;

// Ring index of the first cell of every seat (0 red, 1 green, 2 yellow, 3 blue).
const kSeatStart = [13, 26, 39, 0];

// Cells where tokens cannot be captured (4 starts + 4 star cells).
const kSafeRing = new Set([0, 8, 13, 21, 26, 34, 39, 47]);

function seatsFor(playerCount) {
  if (playerCount <= 2) return [0, 2];
  if (playerCount === 3) return [0, 1, 2];
  return [0, 1, 2, 3];
}

function freshTokens() {
  return Array.from({ length: 4 }, () => new Array(kTokensPerPlayer).fill(-1));
}

function copyTokens(tokens) {
  return Array.from({ length: 4 }, (_, s) => {
    const row = Array.isArray(tokens[s]) ? tokens[s] : [];
    const copy = row.slice(0, kTokensPerPlayer);
    while (copy.length < kTokensPerPlayer) copy.push(-1);
    return copy.map((v) => (Number.isFinite(v) ? Math.trunc(v) : -1));
  });
}

class LudoEngine {
  constructor({ playerCount = 4, unlockWithSixOnly = false, tokens = null } = {}) {
    this.playerCount = playerCount;
    this.unlockWithSixOnly = unlockWithSixOnly;
    this.seats = seatsFor(playerCount);
    this.tokens = tokens ? copyTokens(tokens) : freshTokens();
  }

  static ringIndexOf(seat, step) {
    return (kSeatStart[((seat % 4) + 4) % 4] + step) % kRingLength;
  }

  static isSafeRing(ringIndex) {
    return kSafeRing.has(ringIndex);
  }

  static isActiveSeatFor(playerCount, seat) {
    return seatsFor(playerCount).includes(seat);
  }

  isActive(seat) {
    return this.seats.includes(seat);
  }

  nextSeat(seat) {
    const i = this.seats.indexOf(seat);
    if (i === -1) return this.seats[0];
    return this.seats[(i + 1) % this.seats.length];
  }

  hasWon(seat) {
    return this.isActive(seat) && this.tokens[seat].every((t) => t === kHomeStep);
  }

  homeCount(seat) {
    return this.tokens[seat].filter((t) => t === kHomeStep).length;
  }

  progressOf(seat) {
    return this.tokens[seat].reduce((sum, t) => sum + t + 1, 0);
  }

  canOpenWith(dice) {
    return dice === 6 || (!this.unlockWithSixOnly && dice === 1);
  }

  legalMoves(seat, dice) {
    const moves = [];
    if (!this.isActive(seat) || !Number.isInteger(dice) || dice < 1 || dice > 6) {
      return moves;
    }

    const mine = this.tokens[seat];
    for (let i = 0; i < mine.length; i += 1) {
      const from = mine[i];
      if (from === kHomeStep) continue;

      let to;
      if (from === -1) {
        if (!this.canOpenWith(dice)) continue;
        to = 0;
      } else {
        to = from + dice;
        if (to > kHomeStep) continue;
      }

      let capturedSeat = null;
      let capturedTokenIndex = null;
      if (to >= 0 && to <= 50) {
        const ring = LudoEngine.ringIndexOf(seat, to);
        if (!LudoEngine.isSafeRing(ring)) {
          for (const other of this.seats) {
            if (other === seat) continue;
            const theirs = this.tokens[other];
            for (let j = 0; j < theirs.length; j += 1) {
              const p = theirs[j];
              if (p >= 0 && p <= 50 && LudoEngine.ringIndexOf(other, p) === ring) {
                capturedSeat = other;
                capturedTokenIndex = j;
              }
            }
          }
        }
      }

      moves.push({
        tokenIndex: i,
        from,
        to,
        capturedSeat,
        capturedTokenIndex,
        captures: capturedSeat !== null && capturedTokenIndex !== null,
        reachesHome: to === kHomeStep,
        opensToken: from === -1,
      });
    }
    return moves;
  }

  /** Applies `dice` with `tokenIndex`. Throws when the move is illegal. */
  apply({ seat, dice, tokenIndex }) {
    const move = this.legalMoves(seat, dice).find((m) => m.tokenIndex === tokenIndex);
    if (!move) {
      throw new Error(`Illegal move for seat ${seat} with dice ${dice}`);
    }

    if (move.capturedSeat !== null && move.capturedTokenIndex !== null) {
      this.tokens[move.capturedSeat][move.capturedTokenIndex] = -1;
    }
    this.tokens[seat][tokenIndex] = move.to;

    const won = this.hasWon(seat);
    return {
      tokens: copyTokens(this.tokens),
      move,
      extraTurn: !won && (dice === 6 || move.captures),
      winnerSeat: won ? seat : null,
    };
  }

  copyTokens() {
    return copyTokens(this.tokens);
  }

  ranking(winnerSeat = null) {
    const order = this.seats.slice();
    order.sort((a, b) => {
      if (a === winnerSeat) return -1;
      if (b === winnerSeat) return 1;
      const byHome = this.homeCount(b) - this.homeCount(a);
      if (byHome !== 0) return byHome;
      return this.progressOf(b) - this.progressOf(a);
    });
    return order;
  }
}

module.exports = {
  LudoEngine,
  seatsFor,
  freshTokens,
  copyTokens,
  kRingLength,
  kHomeStep,
  kFirstHomeStep,
  kTokensPerPlayer,
  kSeatStart,
  kSafeRing,
};
