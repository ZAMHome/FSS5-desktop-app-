import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const root = process.cwd();
const version = "5.1.0.13";
const base = `Version/${version}`;
const assets = path.join(root, base, "assets");
const patches = path.join(root, "patches", version);
const read = p => fs.readFileSync(path.join(root, p), "utf8");
const esc = value => String(value ?? "").replace(/\\|/g, "\\\\|").replace(/\r?\n/g, "<br>").replace(/</g, "&lt;");
const rows = entries => entries.map(([k,v]) => `| \`${esc(k)}\` | ${esc(v)} |`).join("\n");
const flatten = (obj, prefix = "") => {
  const out = [];
  for (const [key, value] of Object.entries(obj ?? {})) {
    const full = prefix ? `${prefix}.${key}` : key;
    if (value && typeof value === "object" && !Array.isArray(value)) out.push(...flatten(value, full));
    else out.push([full, value]);
  }
  return out;
};
const importLocal = async file => import(pathToFileURL(path.join(root, file)).href + `?v=${fs.statSync(path.join(root,file)).mtimeMs}`);
const lines = [
  `# Реестр локализации Flydigi Space Station ${version}`,
  "",
  "> Файл формируется автоматически GitHub Actions при изменении ресурсов локализации. Для словарей указаны исходный ключ/текст и соответствующий русский вариант. Для CSS фиксируются селекторы и добавленные правила.",
  "",
  `Версия приложения: **${version}**  `,
  `Последнее обновление реестра: **${new Date().toISOString()}**`,
  ""
];

const translationPath = `${base}/locales/ru/translation.json`;
const translation = JSON.parse(read(translationPath));
const translationRows = flatten(translation).sort((a,b)=>a[0].localeCompare(b[0],"en"));
lines.push("## 1. `locales/ru/translation.json`", "", `Всего записей: **${translationRows.length}**`, "", "| Ключ | Русский текст |", "|---|---|", rows(translationRows), "");

const desktopPath = `patches/${version}/desktop-localization.js`;
const desktop = await importLocal(desktopPath);
for (const name of ["ruControllerPatch","ruDockPatch","ruKeyboardPatch","ruLegalText","ruPrivacy","ruLegalTextAdditional1","ruLegalTextAdditional2","ruLegalTextAdditional3"]) {
  const dict = desktop[name];
  if (!dict || typeof dict !== "object") continue;
  const entries = flatten(dict).sort((a,b)=>a[0].localeCompare(b[0],"en"));
  lines.push(`### ${name} — ресурс для \`index-CLoJfle1.js\``, "", `Записей: **${entries.length}**`, "", "| Ключ / исходный текст | Русский текст |", "|---|---|", rows(entries), "");
}

const xhPath = `patches/${version}/xhaptics-localization.js`;
const xh = await importLocal(xhPath);
const xhEntries = Object.entries(xh.ruXhapticsText ?? {}).sort((a,b)=>a[0].localeCompare(b[0],"en"));
lines.push("## 3. `XHapticsPage-CTJ4efRf.js`", "", `Словарь X-Haptics: **${xhEntries.length}** записей. Дополнительно используется функция нормализации текста и точечная правка отображения длинных названий профилей.`, "", "| Исходный текст / ключ | Русский текст |", "|---|---|", rows(xhEntries), "");

const cssPath = `patches/${version}/xhaptics-overrides.css`;
const css = read(cssPath).replace(/\/\*[\s\S]*?\*\//g, "");
const cssRules = [];
const ruleRe = /([^{}]+)\\{([^{}]*)\\}/g;
for (const match of css.matchAll(ruleRe)) {
  const selector = match[1].trim().replace(/\s+/g," ");
  const declarations = match[2].trim().split(";").map(x=>x.trim()).filter(Boolean).join("; ");
  if (selector && declarations) cssRules.push([selector, declarations]);
}
lines.push("## 4. `XHapticsPage-BAPphTTC.css`", "", `CSS-правила из сопровождающего файла переопределений: **${cssRules.length}**. Это структурные/адаптивные правки отображения русскоязычных надписей, а не словарные переводы.`, "", "| Селектор | Добавленные/изменённые свойства |", "|---|---|", rows(cssRules), "");

lines.push(
  "## 5. `i18n-DZBUGHTE.js`",
  "",
  "Файл содержит общий runtime i18n (инициализация, выбор языка, доступ к переводам). В текущем манифесте он отмечен как неизменённый ресурс: самостоятельных русских словарных замен в нём не зафиксировано. Он включён в комплект версии для сохранения целостности зависимостей.",
  "",
  "## 6. Как читать раздел по `index-CLoJfle1.js`",
  "",
  "Русские ресурсы для контроллеров, док-станций, клавиатуры, приватности и юридических текстов вынесены в отдельные словари `desktop-localization.js`. Они интегрируются в основной bundle `index-CLoJfle1.js`; таблицы выше показывают точные пары «ключ/исходный текст → русский текст», а не весь минифицированный код.",
  "",
  "## Источники данных",
  "",
  `- \`${translationPath}\``,
  `- \`patches/${version}/desktop-localization.js\``,
  `- \`patches/${version}/xhaptics-localization.js\``,
  `- \`patches/${version}/xhaptics-overrides.css\``,
  `- \`patches/${version}/manifest.json\``,
  ""
);

const output = path.join(root, base, "LOCALIZATION-CATALOG.md");
fs.writeFileSync(output, lines.join("\n"), "utf8");
console.log(`Generated ${output}`);
