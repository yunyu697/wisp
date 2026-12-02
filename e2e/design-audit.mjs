// Wisp 主壳 · 设计合同门禁（DPP-1.0 v1.2.1）
// 用法：
//   node e2e/design-audit.mjs --update      # 从定稿 HTML 实测，回写合同 render 段
//   node e2e/design-audit.mjs --verify      # 比对合同与实测（默认）
//   node e2e/design-audit.mjs --emit-dart ../design/flutter/wisp_tokens.dart
// 退出码：0 通过 / 1 未达标 / 2 配置或读取失败

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const projectRoot = path.resolve(here, '..');
const args = process.argv.slice(2);
const has = f => args.includes(f);
const val = f => { const i = args.indexOf(f); return i > -1 ? args[i + 1] : null; };

const contractPath = path.resolve(projectRoot, val('--contract') || 'design/design-contract.json');
const contract = JSON.parse(fs.readFileSync(contractPath, 'utf8'));
const htmlPath = path.resolve(projectRoot, val('--html') || contract.design.file);
const auditDir = path.join(projectRoot, 'design', 'render-audit');

function chromePath() {
  if (val('--chrome')) return val('--chrome');
  if (process.env.WISP_CHROME) return process.env.WISP_CHROME;
  const base = process.env.LOCALAPPDATA || process.env.HOME || '';
  const pw = path.join(base, 'ms-playwright');
  const dyn = [];
  if (fs.existsSync(pw)) {
    const dirs = fs.readdirSync(pw);
    for (const d of dirs) {
      if (d.startsWith('chromium_headless_shell-')) dyn.unshift(path.join(pw, d, 'chrome-headless-shell-win64', 'chrome-headless-shell.exe'));
    }
    for (const d of dirs) {
      if (d.startsWith('chromium-')) dyn.push(path.join(pw, d, 'chrome-win64', 'chrome.exe'));
    }
  }
  const candidates = [
    ...dyn,
    'C:/Program Files/Google/Chrome/Application/chrome.exe',
    'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
    path.join(base, 'Google/Chrome/Application/chrome.exe'),
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/usr/bin/google-chrome',
    '/usr/bin/chromium'
  ];
  const hit = candidates.find(p => fs.existsSync(p));
  if (!hit) { console.error('找不到无头 Chromium，请用 --chrome 指定'); process.exit(2); }
  return hit;
}

function sha256(p) {
  return crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
}

function unescapeHtml(s) {
  return s.replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
}

function measure(state) {
  const q = `?dump=1${state.query || ''}`;
  const url = pathToFileURL(htmlPath).href + q;
  let out;
  try {
    out = execFileSync(chromePath(), [
      '--headless', '--disable-gpu', '--no-first-run', '--hide-scrollbars',
      `--window-size=${state.viewport[0]},${state.viewport[1]}`,
      '--virtual-time-budget=5000', '--dump-dom', url
    ], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, stdio: ['ignore', 'pipe', 'ignore'] });
  } catch (e) {
    throw new Error(`渲染失败（${state.key}）：${e.message}`);
  }
  const m = out.match(/<pre id="probe"[^>]*>([\s\S]*?)<\/pre>/);
  if (!m) throw new Error(`读不到测量结果（${state.key}）`);
  return JSON.parse(unescapeHtml(m[1]));
}

function runSelftest() {
  const url = pathToFileURL(htmlPath).href + '?selftest=1';
  let out;
  try {
    out = execFileSync(chromePath(), [
      '--headless', '--disable-gpu', '--no-first-run', '--hide-scrollbars',
      '--window-size=1440,900', '--virtual-time-budget=8000', '--dump-dom', url
    ], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, stdio: ['ignore', 'pipe', 'ignore'] });
  } catch (e) {
    throw new Error(`交互自检渲染失败：${e.message}`);
  }
  const m = out.match(/<pre id="probe"[^>]*>([\s\S]*?)<\/pre>/);
  if (!m) throw new Error('读不到交互自检结果');
  return JSON.parse(unescapeHtml(m[1]));
}

const TOL = {
  geometry: contract.gate.geometryTolerancePx ?? 2,
  radius: contract.gate.radiusTolerancePx ?? 0.5,
  padding: contract.gate.paddingTolerancePx ?? 1
};

const hexToRgb = h => {
  const n = h.replace('#', '');
  return [0, 2, 4].map(i => parseInt(n.slice(i, i + 2), 16));
};
const parseColor = c => {
  if (!c) return null;
  if (c.startsWith('#')) return { rgb: hexToRgb(c), a: 1 };
  const m = c.match(/rgba?\(([^)]+)\)/);
  if (!m) return null;
  const p = m[1].split(',').map(x => parseFloat(x.trim()));
  return { rgb: p.slice(0, 3), a: p.length > 3 ? p[3] : 1 };
};
const colorEq = (a, b) => {
  const x = parseColor(a), y = parseColor(b);
  if (!x || !y) return a === b;
  return x.rgb.every((v, i) => Math.abs(v - y.rgb[i]) <= 1) && Math.abs(x.a - y.a) < 0.01;
};
const near = (a, b, t) => Math.abs(a - b) <= t;

function checkTokens(state, data, diffs) {
  const theme = contract.themes[contract.skin][state.theme];
  if (!theme) return;
  const pairs = [
    ['colors', Object.keys(theme.colors)],
    ['sizes', Object.keys(theme.sizes)],
    ['radii', Object.keys(theme.radii)],
    ['space', Object.keys(theme.space)]
  ];
  for (const [group, keys] of pairs) {
    for (const k of keys) {
      const want = theme[group][k];
      const got = data.tokens?.[group]?.[k];
      const ok = group === 'colors' ? colorEq(want, got) : near(Number(want), Number(got), 0.01);
      if (!ok) diffs.push({ state: state.key, kind: 'token', name: `${group}.${k}`, want, got });
    }
  }
  for (const [name, spec] of Object.entries(theme.type)) {
    const got = data.tokens?.type?.[name === 'bodyStrong' ? 'body' : name];
    if (name === 'bodyStrong') continue;
    if (got !== undefined && !near(spec.size, got, 0.01)) {
      diffs.push({ state: state.key, kind: 'token', name: `type.${name}.size`, want: spec.size, got });
    }
  }
}

function checkRender(state, data, base, diffs) {
  for (const [key, want] of Object.entries(base.boxes)) {
    const got = data.boxes[key];
    if (!got) { diffs.push({ state: state.key, key, kind: 'missing' }); continue; }
    for (const f of ['x', 'y', 'w', 'h']) {
      if (!near(want[f], got[f], TOL.geometry)) {
        diffs.push({ state: state.key, key, kind: 'geometry', field: f, want: want[f], got: got[f], delta: +(got[f] - want[f]).toFixed(1) });
      }
    }
  }
  for (const [key, want] of Object.entries(base.styles)) {
    const got = data.styles[key];
    if (!got) { diffs.push({ state: state.key, key, kind: 'missing-style' }); continue; }
    if (!colorEq(want.bg, got.bg)) diffs.push({ state: state.key, key, kind: 'bg', want: want.bg, got: got.bg });
    if (!colorEq(want.color, got.color)) diffs.push({ state: state.key, key, kind: 'color', want: want.color, got: got.color });
    if (!near(want.radius, got.radius, TOL.radius)) diffs.push({ state: state.key, key, kind: 'radius', want: want.radius, got: got.radius });
    if (!near(want.fontSize, got.fontSize, 0.01)) diffs.push({ state: state.key, key, kind: 'fontSize', want: want.fontSize, got: got.fontSize });
    if (want.fontWeight !== got.fontWeight) diffs.push({ state: state.key, key, kind: 'fontWeight', want: want.fontWeight, got: got.fontWeight });
    if (!near(want.lineHeight, got.lineHeight, 0.5)) diffs.push({ state: state.key, key, kind: 'lineHeight', want: want.lineHeight, got: got.lineHeight });
    want.padding.forEach((v, i) => {
      if (!near(v, got.padding[i], TOL.padding)) diffs.push({ state: state.key, key, kind: `padding.${['top', 'right', 'bottom', 'left'][i]}`, want: v, got: got.padding[i] });
    });
  }
}

async function main() {
  if (!fs.existsSync(htmlPath)) { console.error('设计文件不存在：' + htmlPath); process.exit(2); }
  const hash = sha256(htmlPath);
  if (has('--verify') || (!has('--update') && !val('--emit-dart'))) {
    if (contract.gate.failOnShaMismatch && hash !== contract.design.sha256) {
      console.error(`设计文件已改动：sha256 ${hash} ≠ 合同 ${contract.design.sha256}`);
      console.error('先确认改动已批准，再用 --update 重新冻结合同。');
      process.exit(2);
    }
  }

  const measurements = {};
  for (const state of contract.states) {
    measurements[state.key] = measure(state);
  }

  if (has('--update')) {
    contract.design.sha256 = hash;
    contract.frozenAt = new Date().toISOString().slice(0, 10);
    contract.render = {};
    for (const state of contract.states) {
      const d = measurements[state.key];
      contract.render[state.key] = {
        viewport: d.viewport,
        theme: d.theme,
        nav: d.nav,
        chatOpen: d.chatOpen,
        boxes: d.boxes,
        styles: d.styles
      };
    }
    fs.writeFileSync(contractPath, JSON.stringify(contract, null, 2) + '\n', 'utf8');
    console.log(`已回写 ${Object.keys(contract.render).length} 个状态到 ${path.relative(projectRoot, contractPath)}`);
    process.exit(0);
  }

  if (val('--emit-dart')) {
    const p = path.resolve(projectRoot, val('--emit-dart'));
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, emitDart(contract), 'utf8');
    console.log('已生成 ' + path.relative(projectRoot, p));
    process.exit(0);
  }

  // verify
  const diffs = [];
  let groups = 0;
  for (const state of contract.states) {
    const base = contract.render[state.key];
    if (!base) { console.error('合同缺少状态 ' + state.key + '，先 --update'); process.exit(2); }
    const d = measurements[state.key];
    checkTokens(state, d, diffs);
    checkRender(state, d, base, diffs);
    groups += Object.keys(base.boxes).length;
  }

  const behavior = runSelftest();
  const behaviorFails = (behavior.items || []).filter(it => !it.ok);
  if (!behaviorFails.length && behavior.pass !== behavior.total) {
    behaviorFails.push({ name: 'selftest 计数不一致', detail: `${behavior.pass}/${behavior.total}` });
  }
  behaviorFails.forEach(it => diffs.push({ state: 'behavior', key: it.n || '未知项', kind: 'behavior', want: 'ok', got: 'fail' }));

  fs.mkdirSync(auditDir, { recursive: true });
  const pass = diffs.length === 0;
  const report = {
    standard: contract.standard,
    contract: path.relative(projectRoot, contractPath),
    design: { file: path.relative(projectRoot, htmlPath), sha256: hash },
    measuredAt: new Date().toISOString(),
    result: pass ? 'pass' : 'fail',
    groups,
    mismatches: diffs.length,
    diffs,
    behavior: { pass: behaviorFails.length ? 0 : behavior.pass, total: behavior.total, viewport: [behavior.viewport, 900] },
    states: contract.states.map((state) => {
      const base = contract.render[state.key] || {};
      const d = measurements[state.key] || {};
      return {
        key: state.key,
        viewport: state.viewport,
        theme: state.theme,
        items: Object.entries(base.boxes || {}).map(([key, want]) => {
          const got = (d.boxes || {})[key];
          return {
            key,
            want,
            got: got || null,
            ok: !!got && Math.abs(got.w - want.w) <= 2 && Math.abs(got.h - want.h) <= 2
          };
        })
      };
    })
  };
  fs.writeFileSync(path.join(auditDir, 'audit.json'), JSON.stringify(report, null, 2) + '\n', 'utf8');
  fs.writeFileSync(path.join(auditDir, 'audit.md'), renderMd(contract, report, measurements), 'utf8');

  console.log(`${pass ? '通过' : '未通过'}：${groups} 组 / ${diffs.length} 项未达标；交互 ${report.behavior.pass}/${report.behavior.total}`);
  if (!pass) diffs.slice(0, 12).forEach(d => console.log(` - ${d.state} ${d.key || d.name} ${d.kind} want=${d.want} got=${d.got}`));
  process.exit(pass ? 0 : 1);
}

function renderMd(contract, report, measurements) {
  const lines = [];
  lines.push('# Wisp 主壳 · 设计基准审计');
  lines.push('');
  lines.push(`- 结果：**${report.result === 'pass' ? '通过' : '未通过'}**（${report.groups} 组 / ${report.mismatches} 项未达标）`);
  lines.push(`- 标准：${contract.standard}`);
  lines.push(`- 设计基准：\`${report.design.file}\`，sha256 \`${report.design.sha256}\``);
  lines.push(`- 合同：\`${report.contract}\`（v${contract.contractVersion}，冻结 ${contract.frozenAt}）`);
  lines.push(`- 测量：headless chromium，deviceScaleFactor=1，滚动条隐藏；容差 ${TOL.geometry}px / 圆角 ${TOL.radius}px`);
  lines.push(`- 交互：${report.behavior.pass}/${report.behavior.total} 通过（?selftest=1，1440×900）`);
  lines.push('');
  for (const state of contract.states) {
    const base = contract.render[state.key];
    if (!base) continue;
    const d = measurements[state.key];
    lines.push(`## ${state.key} · ${state.viewport.join('×')} · ${state.theme}`);
    lines.push('');
    lines.push('| 元素 | 实测 w×h | 合同 w×h | 结论 |');
    lines.push('| --- | --- | --- | --- |');
    for (const [key, b] of Object.entries(base.boxes)) {
      const g = d.boxes[key] || {};
      const ok = g.w !== undefined && ['x', 'y', 'w', 'h'].every(f => near(b[f], g[f], TOL.geometry));
      lines.push(`| ${key} | ${g.w ?? '-'}×${g.h ?? '-'} | ${b.w}×${b.h} | ${ok ? 'PASS' : 'FAIL'} |`);
    }
    lines.push('');
  }
  lines.push('## 未达标项');
  lines.push('');
  if (!report.diffs.length) lines.push('无。');
  else {
    lines.push('| 状态 | 元素/令牌 | 项 | 合同值 | 实测值 | 差值 |');
    lines.push('| --- | --- | --- | --- | --- | --- |');
    for (const d of report.diffs) lines.push(`| ${d.state} | ${d.key || d.name} | ${d.kind} | ${d.want ?? '-'} | ${d.got ?? '-'} | ${d.delta ?? '-'} |`);
  }
  lines.push('');
  lines.push('> 本报告只验证「定稿 HTML ↔ 合同」。Flutter 产物接入后，同一脚本按 `parity.config.json` 在应用侧再跑一遍，才算应用对齐。');
  return lines.join('\n') + '\n';
}

function emitDart(c) {
  const light = c.themes[c.skin].light;
  const dark = c.themes[c.skin].dark;
  const color = (hex, name) => `  static const Color ${name} = Color(0xFF${hex.replace('#', '').toUpperCase()});`;
  const out = [];
  out.push('// GENERATED from design/design-contract.json — 不要手改。');
  out.push(`// contract v${c.contractVersion} / ${c.standard} / frozen ${c.frozenAt}`);
  out.push("import 'dart:ui' show Color;");
  out.push('');
  out.push('class WispColorsLight {');
  for (const [k, v] of Object.entries(light.colors)) out.push(color(v, k));
  out.push('}');
  out.push('');
  out.push('class WispColorsDark {');
  for (const [k, v] of Object.entries(dark.colors)) out.push(color(v, k));
  out.push('}');
  out.push('');
  out.push('class WispMetrics {');
  for (const [k, v] of Object.entries(light.sizes)) out.push(`  static const double ${k} = ${v};`);
  for (const [k, v] of Object.entries(light.radii)) out.push(`  static const double radius${k[0].toUpperCase() + k.slice(1)} = ${v};`);
  for (const [k, v] of Object.entries(light.space)) out.push(`  static const double space${k[0].toUpperCase() + k.slice(1)} = ${v};`);
  out.push('  static const double breakpointThreeColumn = 1200;');
  out.push('  static const double breakpointTwoColumn = 900;');
  out.push('  static const double tabbarHeight = 56;');
  out.push('}');
  out.push('');
  out.push('class WispType {');
  for (const [k, s] of Object.entries(light.type)) {
    out.push(`  static const double ${k}Size = ${s.size};`);
    out.push(`  static const int ${k}Weight = ${s.weight};`);
    out.push(`  static const double ${k}Height = ${s.lineHeight};`);
  }
  out.push('}');
  out.push('');
  return out.join('\n');
}

main().catch(e => { console.error(e.message); process.exit(2); });
