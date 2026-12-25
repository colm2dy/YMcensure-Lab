// Offline test: loads only the pure view reducer from the actual embedded HTML.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const html = fs.readFileSync(path.join(__dirname, 'ui/index.html'), 'utf8');
const reducer = html.match(/\/\/ BEGIN DESKTOP_LIST_STATUS_REDUCER([\s\S]*?)\/\/ END DESKTOP_LIST_STATUS_REDUCER/);
assert.ok(reducer);
const reduce = vm.runInNewContext(reducer[1] + '\nreduceDesktopListStatus');
const base = { patch:'ok', connected:true, enabled:true, listCount:0, reachable:true, listReloading:false, listReloadError:'' };
const at = 100000;
let s = reduce(null, base, at);
assert.equal(s.phase, 'waiting'); // zero before first observed result does not establish an empty DB
s = reduce(s, {...base, listCount:7}, at);
assert.equal(s.phase, 'unverified'); // count is not proof of freshness or individual ID presence
assert.equal(s.lastConfirmed, null);
s = reduce(s, {...base, listReloading:true}, at+100);
assert.equal(s.phase, 'refreshing');
s = reduce(s, base, at+200);
assert.equal(s.phase, 'empty'); assert.equal(s.completion,'confirmed'); assert.equal(s.lastConfirmed.count,0);
s = reduce(s, {...base, listReloading:true}, at+300);
s = reduce(s, {...base,listCount:12}, at+400);
assert.equal(s.phase,'ready'); assert.equal(s.lastConfirmed.count,12);
assert.equal(s.completion,'confirmed');
assert.equal(reduce(s,{...base,listCount:12,missingTrackID:'diagnostic'},at+500).phase,'ready');
assert.equal(reduce(s,{...base,listCount:12,missingTrackID:'diagnostic'},at+500).missingTrackID,undefined); // no inferred coverage or track ID storage
let snapshot=reduce(s,{...base,listCount:12},at+400+20*60*1000);
assert.equal(snapshot.phase,'stale'); assert.equal(snapshot.lastConfirmed.count,12);
snapshot=reduce(s,{...base,listCount:13},at+500);
assert.equal(snapshot.phase,'stale'); assert.equal(snapshot.reportedCount,13); assert.equal(snapshot.lastConfirmed.count,12);
snapshot=reduce(s,{...base,listCount:12,reachable:false},at+500);
assert.equal(snapshot.phase,'unreachable'); assert.equal(snapshot.fresh,false); assert.equal(snapshot.lastConfirmed.count,12);
snapshot=reduce(snapshot,{...base,listCount:12},at+600);
assert.equal(snapshot.phase,'stale'); assert.equal(snapshot.fresh,false);
snapshot=reduce(snapshot,{...base,listCount:12,listReloading:true},at+700);
snapshot=reduce(snapshot,{...base,listCount:12},at+800);
assert.equal(snapshot.phase,'ready'); assert.equal(snapshot.fresh,true); assert.equal(snapshot.completion,'confirmed');
snapshot=reduce(s,{...base,listCount:12,listReloading:true},at+500);
snapshot=reduce(snapshot,{...base,listCount:13,reachable:false},at+600);
assert.equal(snapshot.phase,'unreachable'); assert.equal(snapshot.completion,'failed');
assert.equal(snapshot.lastConfirmed.count,12); assert.equal(snapshot.fresh,false);
snapshot=reduce(snapshot,{...base,listCount:12},at+700);
assert.equal(snapshot.phase,'stale'); assert.equal(snapshot.fresh,false);
snapshot=reduce(s,{...base,listCount:12,listReloading:true},at+500);
snapshot=reduce(snapshot,{...base,listCount:0,listReloadError:'timeout'},at+30500);
assert.equal(snapshot.phase,'failed'); assert.equal(snapshot.completion,'failed'); assert.equal(snapshot.lastConfirmed.count,12);
snapshot=reduce(s,{...base,listCount:12,connected:false},at+500);
assert.equal(snapshot.phase,'disconnected'); assert.equal(snapshot.lastConfirmed.count,12);
snapshot=reduce(snapshot,{...base,listCount:12},at+600);
assert.equal(snapshot.phase,'stale'); // reconnected, no new observed result
snapshot=reduce(s,{...base,listCount:12,listReloading:true},at+500);
snapshot=reduce(snapshot,{...base,connected:false,listCount:0},at+600);
assert.equal(snapshot.completion,'failed'); assert.equal(snapshot.lastConfirmed.count,12);
assert.equal(reduce(snapshot,{...base,listCount:0},at+700).phase,'stale'); // cannot treat missed completion as success
assert.equal(reduce(null,{...base,listCount:-1},at).reportedCount,null);
assert.equal(reduce(null,{...base,listCount:3,listReloadError:'timeout'},at).phase,'failed');
assert.equal(reduce(s,{...base,listCount:12},at+500).completion,null); // ordinary renders never invent refresh toast
console.log('PASS: UI-only waiting, unverified count, manual empty/ready, failed timeout, retained status, unreachable/recovery, disconnect/staleness, unknown individual ID');

// The text comes from the actual embedded UI; no native client, data or IPC.
const presentation = html.match(/\/\/ BEGIN DESKTOP_LIST_STATUS_PRESENTATION([\s\S]*?)\/\/ END DESKTOP_LIST_STATUS_PRESENTATION/);
assert.ok(presentation);
const { describe, next } = vm.runInNewContext(presentation[1] +
  '\n({ describe:describeDesktopListStatus, next:desktopListNextAction })',
  { num:n => String(n), fmtTime:() => '12:00' });
const manualPath = '⋯ у трека → «Подменить трек» → «Подменить аудио»';
for (const phase of ['waiting','unverified','empty','stale','failed']) {
  const hint = next({phase}, true);
  assert.match(hint, /«Обновить список»/);
  assert.ok(hint.includes(manualPath));
  assert.match(hint, /свой аудиофайл, который вы вправе использовать/);
}
const readyHint = next({phase:'ready'}, true);
assert.ok(readyHint.includes(manualPath));
assert.match(readyHint, /Если нужной записи нет/); // conditional, not a count-based inference
assert.doesNotMatch(readyHint, /«Обновить список»/);
assert.equal(next({phase:'refreshing'}, true), 'Дождитесь завершения обновления.');
for (const [phase, reachable] of [
  ['disconnected', false], ['unreachable', false], ['unreachable', true], ['failed', false]
]) {
  const hint = next({phase}, reachable);
  assert.match(hint, /Проверьте/);
  assert.doesNotMatch(hint, /«Обновить список»|Подменить аудио/);
}
const confirmedText = describe(s, true);
assert.match(confirmedText, /последнее обновление списка подтверждено/);
assert.match(confirmedText, /записей по данным клиента: 12/);
assert.match(confirmedText, /последнее подтверждение: 12 · 12:00/);
assert.match(confirmedText, /наличие конкретного ID и воспроизведение не проверены/);
const failedText = describe(reduce(s,{...base,listCount:0,listReloadError:'timeout'},at+500),true);
assert.match(failedText, /обновление не подтверждено/);
assert.match(failedText, /последнее подтверждение: 12 · 12:00/);
assert.match(failedText, /записей по данным клиента: 0/);
const disconnectedText = describe(reduce(s,{...base,connected:false},at+500),false);
assert.doesNotMatch(disconnectedText, /записей по данным клиента/);
assert.match(disconnectedText, /последнее подтверждение: 12/);
// Exactly the existing operation and disabled condition; only labels changed.
assert.match(html, /data-act="reloadList" id="b-reload-list" title="Обновить список:[^"]+">Обновить список<\/button>/);
assert.match(html, /\$\('b-reload-list'\)\.disabled = reloading \|\| !s\.connected;/);
assert.match(html, /\$\('b-reload-list'\)\.textContent = reloading \? 'Обновляем список…' : 'Обновить список';/);
assert.match(html, /describeDesktopListStatus\(desktopListStatus, s\.reachable === true\)/);
assert.doesNotMatch(html, /обновляем треки…|>обновить треки<|: 'обновить треки'/);
console.log('PASS: existing native menu for own files, contextual next steps, retained counts, unchanged reload action, no inferred playback');
