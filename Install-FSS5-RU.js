"use strict";
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const crypto = require("node:crypto");
const { spawnSync } = require("node:child_process");

const VERSION = "5.1.0.13";
const EXE = "Flydigi Space Station.exe";
const ROOT = process.argv[process.argv.indexOf("--install-root") + 1] ||
  path.join(process.env.ProgramFiles || "C:\\Program Files", "Flydigi Space Station");
const PAYLOAD = __dirname;
const RUNTIME = path.join(PAYLOAD, "Runtime", "Node");
const NODE = path.join(RUNTIME, "node.exe");
const ASSETS = [
  ["index-CLoJfle1.js", ".vite/renderer/main_window/assets/index-CLoJfle1.js"],
  ["i18n-DZBUGHTE.js", ".vite/renderer/main_window/assets/i18n-DZBUGHTE.js"],
  ["XHapticsPage-CTJ4efRf.js", ".vite/renderer/main_window/assets/XHapticsPage-CTJ4efRf.js"],
  ["XHapticsPage-BAPphTTC.css", ".vite/renderer/main_window/assets/XHapticsPage-BAPphTTC.css"]
];
function say(s) { console.log(s); }
function die(s) { throw new Error(s); }
function file(p) { try { return fs.statSync(p).isFile(); } catch { return false; } }
function hash(p) { return crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex"); }
function cli(pkg, binName) {
  const pj = path.join(RUNTIME, "node_modules", ...pkg.split("/"), "package.json");
  if (!file(pj)) die("Не найден встроенный пакет " + pkg);
  const meta = JSON.parse(fs.readFileSync(pj, "utf8"));
  let entry = meta.bin;
  if (entry && typeof entry === "object") entry = entry[binName] || entry[Object.keys(entry)[0]];
  if (typeof entry !== "string") die("Не удалось определить CLI пакета " + pkg);
  const result = path.resolve(path.dirname(pj), entry);
  if (!file(result)) die("Не найден CLI-файл " + result);
  return result;
}
function run(tool, args, label) {
  const p = spawnSync(NODE, [tool, ...args], { encoding: "utf8", windowsHide: false, maxBuffer: 32 * 1024 * 1024 });
  const out = [p.stdout, p.stderr].filter(Boolean).join("").trim();
  if (out) say(out);
  if (p.error) die(label + ": " + p.error.message);
  if (p.status !== 0) die(label + " завершилась с кодом " + p.status);
  return out;
}
function fuseState(output, name) {
  const lines = output.split(/\r?\n/);
  const line = lines.find(x => x.includes(name));
  if (!line) die("Не удалось определить состояние Electron Fuse " + name + ":\n" + output);
  if (/\b(enabled|true)\b/i.test(line)) return "Enabled";
  if (/\b(disabled|false)\b/i.test(line)) return "Disabled";
  die("Неизвестное состояние Electron Fuse " + name + ": " + line);
}
function ensureClosed() {
  const p = spawnSync("tasklist.exe", ["/FI", "IMAGENAME eq " + EXE, "/NH"], { encoding: "utf8", windowsHide: true });
  if (p.status === 0 && (p.stdout || "").toLowerCase().includes(EXE.toLowerCase()))
    die("Сначала закройте Flydigi Space Station и повторите установку.");
}
function main() {
  if (process.platform !== "win32") die("Этот патчер предназначен для Windows.");
  if (!file(NODE)) die("В установщике отсутствует portable Node.js.");
  const exe = path.join(ROOT, EXE);
  const resources = path.join(ROOT, "resources");
  const asar = path.join(resources, "app.asar");
  const versionRoot = path.join(PAYLOAD, "Version", VERSION);
  const sourceAssets = path.join(versionRoot, "assets");
  const translation = path.join(versionRoot, "locales", "ru", "translation.json");
  const asarCli = cli("@electron/asar", "asar");
  const fusesCli = cli("@electron/fuses", "electron-fuses");
  if (!file(exe) || !file(asar)) die("Не найден EXE или resources\\app.asar в каталоге " + ROOT);
  if (!file(translation)) die("Не найден translation.json.");
  for (const item of ASSETS) if (!file(path.join(sourceAssets, item[0]))) die("Не найден ресурс патча " + item[0]);
  ensureClosed();

  const stamp = new Date().toISOString().replace(/[-:.]/g, "");
  const backup = path.join(ROOT, "FSS5-RU-backup-" + stamp);
  const exeBackup = path.join(backup, EXE);
  const asarBackup = path.join(backup, "app.asar");
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "FSS5-RU-"));
  const extracted = path.join(temp, "extracted");
  const verified = path.join(temp, "verified");
  const staged = path.join(resources, "app.asar.fss5ru.tmp");
  let exeTouched = false;
  let asarTouched = false;
  let backupsReady = false;
  try {
    fs.mkdirSync(backup, { recursive: true });
    fs.copyFileSync(exe, exeBackup);
    fs.copyFileSync(asar, asarBackup);
    backupsReady = true;
    say("Резервные копии созданы: " + backup);

    say("\nЭтап 1/5. Распаковка app.asar...");
    run(asarCli, ["extract", asar, extracted], "Распаковка app.asar");
    say("\nЭтап 2/5. Проверка структуры...");
    for (const item of ASSETS) {
      if (!file(path.join(extracted, item[1]))) die("В app.asar отсутствует ресурс " + item[1]);
    }
    say("\nЭтап 3/5. Применение русификации...");
    for (const item of ASSETS) {
      fs.copyFileSync(path.join(sourceAssets, item[0]), path.join(extracted, item[1]));
      say("Заменён " + item[0]);
    }
    const ruDir = path.join(extracted, ".vite", "renderer", "main_window", "locales", "ru");
    fs.mkdirSync(ruDir, { recursive: true });
    fs.copyFileSync(translation, path.join(ruDir, "translation.json"));

    say("\nЭтап 4/5. Сборка и контроль app.asar...");
    run(asarCli, ["pack", extracted, staged], "Сборка app.asar");
    run(asarCli, ["extract", staged, verified], "Проверка app.asar");
    for (const item of ASSETS) {
      const src = path.join(sourceAssets, item[0]);
      const dst = path.join(verified, item[1]);
      if (!file(dst) || hash(src) !== hash(dst)) die("Контроль архива не пройден: " + item[0]);
    }
    const verifiedTranslation = path.join(verified, ".vite", "renderer", "main_window", "locales", "ru", "translation.json");
    if (!file(verifiedTranslation) || hash(translation) !== hash(verifiedTranslation)) die("Контроль translation.json не пройден.");

    say("\nЭтап 5/5. Проверка и изменение Electron Fuse...");
    const before = run(fusesCli, ["read", "--app", exe], "Чтение Electron Fuse");
    const integrity = fuseState(before, "EnableEmbeddedAsarIntegrityValidation");
    if (fuseState(before, "OnlyLoadAppFromAsar") !== "Enabled") die("OnlyLoadAppFromAsar не Enabled. EXE оставлен без изменений.");
    if (integrity !== "Disabled") {
      exeTouched = true;
      run(fusesCli, ["write", "--app", exe, "EnableEmbeddedAsarIntegrityValidation=off"], "Отключение ASAR integrity validation");
    } else say("ASAR integrity validation уже отключена.");
    const after = run(fusesCli, ["read", "--app", exe], "Повторное чтение Electron Fuse");
    if (fuseState(after, "EnableEmbeddedAsarIntegrityValidation") !== "Disabled") die("Не удалось отключить ASAR integrity validation.");
    if (fuseState(after, "OnlyLoadAppFromAsar") !== "Enabled") die("OnlyLoadAppFromAsar изменился; установка отменена.");

    asarTouched = true;
    fs.copyFileSync(staged, asar);
    if (hash(staged) !== hash(asar)) die("Контроль установленного app.asar не пройден.");
    say("\nРусификация Flydigi Space Station " + VERSION + " успешно установлена.");
    say("Резервные копии сохранены: " + backup);
  } catch (e) {
    say("\nОШИБКА: " + e.message);
    if (backupsReady && exeTouched) {
      try { fs.copyFileSync(exeBackup, exe); say("Исходный EXE восстановлен."); }
      catch (r) { say("КРИТИЧЕСКИ: не удалось восстановить EXE: " + r.message); }
    }
    if (backupsReady && asarTouched) {
      try { fs.copyFileSync(asarBackup, asar); say("Исходный app.asar восстановлен."); }
      catch (r) { say("КРИТИЧЕСКИ: не удалось восстановить app.asar: " + r.message); }
    }
    say("Резервные копии: " + backup);
    process.exitCode = 1;
  } finally {
    try { fs.rmSync(temp, { recursive: true, force: true }); } catch {}
    try { fs.rmSync(staged, { force: true }); } catch {}
  }
}
try { main(); } catch (e) { say("ОШИБКА: " + e.message); process.exitCode = 1; }
