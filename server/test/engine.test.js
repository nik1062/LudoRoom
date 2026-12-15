'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const {
  LudoEngine,
  seatsFor,
  freshTokens,
  kHomeStep,
  kTokensPerPlayer,
} = require('../ludo-engine');

function engineWith(tokens, options = {}) {
  return new LudoEngine({
    playerCount: options.playerCount || 4,
    unlockWithSixOnly: options.unlockWithSixOnly === true,
    tokens,
  });
}

function emptyRows() {
  return freshTokens();
}

test('seats: 2 players sit opposite, 3 and 4 fill in order', () => {
  assert.deepEqual(seatsFor(2), [0, 2]);
  assert.deepEqual(seatsFor(3), [0, 1, 2]);
  assert.deepEqual(seatsFor(4), [0, 1, 2, 3]);
});

test('nextSeat cycles only through active seats', () => {
  const engine = new LudoEngine({ playerCount: 2 });
  assert.equal(engine.nextSeat(0), 2);
  assert.equal(engine.nextSeat(2), 0);
});

test('a fresh board has four tokens per seat in the base', () => {
  const engine = new LudoEngine({ playerCount: 4 });
  for (const seat of engine.seats) {
    assert.equal(engine.tokens[seat].length, kTokensPerPlayer);
    assert.deepEqual(engine.tokens[seat], [-1, -1, -1, -1]);
  }
});

test('classic rule: only a six opens a token', () => {
  const engine = engineWith(emptyRows(), { unlockWithSixOnly: true });
  assert.equal(engine.legalMoves(0, 1).length, 0);
  assert.equal(engine.legalMoves(0, 6).length, kTokensPerPlayer);
});

test('relaxed rule: a one also opens a token', () => {
  const engine = engineWith(emptyRows());
  assert.equal(engine.legalMoves(0, 1).length, kTokensPerPlayer);
  assert.equal(engine.legalMoves(0, 3).length, 0);
});

test('opening a token grants another roll', () => {
  const engine = engineWith(emptyRows());
  const outcome = engine.apply({ seat: 0, dice: 6, tokenIndex: 0 });
  assert.equal(outcome.tokens[0][0], 0);
  assert.equal(outcome.extraTurn, true);
  assert.equal(outcome.winnerSeat, null);
});

test('ring index follows the seat start offset', () => {
  assert.equal(LudoEngine.ringIndexOf(0, 0), 13);
  assert.equal(LudoEngine.ringIndexOf(1, 0), 26);
  assert.equal(LudoEngine.ringIndexOf(2, 0), 39);
  assert.equal(LudoEngine.ringIndexOf(3, 0), 0);
  assert.equal(LudoEngine.ringIndexOf(0, 51), 12);
});

test('a normal roll advances without an extra turn', () => {
  const tokens = emptyRows();
  tokens[0][0] = 5;
  const engine = engineWith(tokens);
  const outcome = engine.apply({ seat: 0, dice: 3, tokenIndex: 0 });
  assert.equal(outcome.tokens[0][0], 8);
  assert.equal(outcome.extraTurn, false);
});

test('a six grants an extra turn', () => {
  const tokens = emptyRows();
  tokens[0][0] = 5;
  const engine = engineWith(tokens);
  const outcome = engine.apply({ seat: 0, dice: 6, tokenIndex: 0 });
  assert.equal(outcome.tokens[0][0], 11);
  assert.equal(outcome.extraTurn, true);
});

test('finished tokens cannot move again', () => {
  const tokens = emptyRows();
  tokens[0][0] = kHomeStep;
  const engine = engineWith(tokens);
  const moves = engine.legalMoves(0, 6);
  assert.equal(moves.some((m) => m.tokenIndex === 0), false);
});

test('capturing sends the opponent home and grants a new roll', () => {
  const tokens = emptyRows();
  tokens[0][0] = 2;
  tokens[1][0] = 42;
  const engine = engineWith(tokens);
  assert.equal(LudoEngine.ringIndexOf(1, 42), 16);

  const outcome = engine.apply({ seat: 0, dice: 1, tokenIndex: 0 });
  assert.equal(outcome.move.captures, true);
  assert.equal(outcome.move.capturedSeat, 1);
  assert.equal(outcome.tokens[1][0], -1);
  assert.equal(outcome.tokens[0][0], 3);
  assert.equal(outcome.extraTurn, true);
});

test('an opponent standing on a safe start cannot be captured', () => {
  const tokens = emptyRows();
  tokens[0][0] = 12; // ring 25 -> +1 = ring 26
  tokens[1][0] = 0; // ring 26, seat 1's safe start cell
  const engine = engineWith(tokens);
  assert.equal(LudoEngine.ringIndexOf(0, 13), 26);
  assert.equal(LudoEngine.ringIndexOf(1, 0), 26);

  const outcome = engine.apply({ seat: 0, dice: 1, tokenIndex: 0 });
  assert.equal(outcome.move.captures, false);
  assert.equal(outcome.tokens[0][0], 13);
  assert.equal(outcome.tokens[1][0], 0);
  assert.equal(outcome.extraTurn, false);
});

test('landing on the same safe cell as an opponent does not capture', () => {
  const tokens = emptyRows();
  tokens[0][0] = 7; // ring 20 -> +1 = ring 21, a safe star cell
  tokens[1][0] = 47; // ring 21
  const engine = engineWith(tokens);
  assert.equal(LudoEngine.ringIndexOf(0, 8), 21);
  assert.equal(LudoEngine.ringIndexOf(1, 47), 21);

  const outcome = engine.apply({ seat: 0, dice: 1, tokenIndex: 0 });
  assert.equal(outcome.move.captures, false);
  assert.equal(outcome.tokens[1][0], 47);
  assert.equal(outcome.extraTurn, false);
});

test('tokens walk through the home column and then home', () => {
  const tokens = emptyRows();
  tokens[0][0] = 49;
  const engine = engineWith(tokens);

  const intoColumn = engine.apply({ seat: 0, dice: 3, tokenIndex: 0 });
  assert.equal(intoColumn.tokens[0][0], 52);

  const home = engine.apply({ seat: 0, dice: 4, tokenIndex: 0 });
  assert.equal(home.tokens[0][0], kHomeStep);
  assert.equal(home.move.reachesHome, true);
});

test('overshooting the home cell is illegal', () => {
  const tokens = emptyRows();
  tokens[0][0] = 53;
  const engine = engineWith(tokens);
  assert.equal(engine.legalMoves(0, 4).length, 0);
});

test('all four tokens home wins the game', () => {
  const tokens = emptyRows();
  tokens[0] = [kHomeStep, kHomeStep, kHomeStep, 53];
  const engine = engineWith(tokens);
  const outcome = engine.apply({ seat: 0, dice: 3, tokenIndex: 3 });
  assert.equal(outcome.winnerSeat, 0);
  assert.equal(outcome.extraTurn, false);
  assert.equal(engine.hasWon(0), true);
});

test('illegal moves throw instead of corrupting the board', () => {
  const engine = engineWith(emptyRows());
  assert.throws(() => engine.apply({ seat: 0, dice: 3, tokenIndex: 0 }));
});

test('ranking puts the winner first and the laziest last', () => {
  const tokens = emptyRows();
  tokens[0] = [10, 10, 10, 10];
  tokens[1] = [kHomeStep, kHomeStep, kHomeStep, 40];
  tokens[2] = [30, 30, 30, 30];
  tokens[3] = [-1, -1, -1, -1];
  const engine = engineWith(tokens);
  const order = engine.ranking(1);
  assert.equal(order[0], 1);
  assert.equal(order[order.length - 1], 3);
});
