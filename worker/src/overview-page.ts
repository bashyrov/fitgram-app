import { dayOf, type DayCount, type FirstSteps, type Overview, type Report, type RetentionRow } from "./overview";
import type { UsageSummary } from "./usage";

const PROVIDERS: Record<string, string> = { apple: "Apple", google: "Google", email: "Почта" };

const AI_FEATURES: [string, string][] = [
    ["scan-food", "Фото еды"],
    ["ai_logged_meal", "Голос"],
    ["ai_meal_refresh", "Пересчёт блюда"],
    ["ai_product_nutrition", "Калории продукта"],
    ["ola-chef", "Идеи блюд от Оли"],
    ["daily-plan", "План дня от Оли"],
    ["daily-insight", "Совет Оли"],
    ["weekly-debrief", "Недельный отчёт"],
    ["initial-recommendations", "План на онбординге"],
];

export function escapeHTML(value: string): string {
    return value
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}

const number = (value: number): string => value.toLocaleString("ru-RU");
const usd = (value: number): string =>
    `$${value.toLocaleString("ru-RU", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
/** YYYY-MM-DD → 27.12 */
const shortDay = (day: string): string => `${day.slice(8)}.${day.slice(5, 7)}`;
const share = (part: number, whole: number): string => (whole === 0 ? "—" : `${Math.round((part / whole) * 100)}%`);
const NO_DATA = `<p class="empty">Нет данных: источник не ответил. Обнови страницу.</p>`;

function tile(label: string, value: string, note: string): string {
    return `<div class="card"><div class="label">${label}</div><div class="value">${value}</div><div class="note">${note}</div></div>`;
}

function dailyChart(title: string, rows: DayCount[], format: (value: number) => string = number): string {
    const max = Math.max(...rows.map((r) => r.count));
    const bars = rows.map((r, i) => {
        const height = max === 0 ? 0 : (r.count / max) * 100;
        const text = `${shortDay(r.day)}: ${format(r.count)}`;
        const edge = i < 4 ? " start" : i > rows.length - 5 ? " end" : "";
        return `<div class="slot${edge}" tabindex="0" aria-label="${text}" data-tip="${text}"><i style="height:${height.toFixed(1)}%"></i></div>`;
    }).join("");
    const first = rows[0];
    const middle = rows[Math.floor(rows.length / 2)];
    const last = rows[rows.length - 1];
    const table = [...rows].reverse().filter((r) => r.count > 0)
        .map((r) => `<tr><td>${shortDay(r.day)}</td><td class="n">${format(r.count)}</td></tr>`).join("");
    return `<div class="card chart"><h3>${title}</h3>
<div class="plot"><span class="max">${max === 0 ? "" : format(max)}</span><div class="bars">${bars}</div></div>
<div class="axis"><span>${first ? shortDay(first.day) : ""}</span><span>${middle ? shortDay(middle.day) : ""}</span><span>${last ? shortDay(last.day) : ""}</span></div>
<details><summary>Таблица</summary><table><thead><tr><th>День</th><th class="n">Значение</th></tr></thead><tbody>${table || `<tr><td colspan="2">Пока пусто</td></tr>`}</tbody></table></details></div>`;
}

function retentionTable(rows: RetentionRow[]): string {
    return `<table><thead><tr><th>Вернулись</th><th class="n">Доля</th><th class="n">Человек</th></tr></thead><tbody>${rows.map((r) =>
        `<tr><td>${r.label}</td><td class="n">${share(r.returned, r.eligible)}</td><td class="n">${r.eligible === 0 ? "рано считать" : `${number(r.returned)} из ${number(r.eligible)}`}</td></tr>`
    ).join("")}</tbody></table>`;
}

function firstStepRows(steps: FirstSteps): string {
    const row = (label: string, value: number | null, whole = steps.registered): string =>
        `<tr><td>${label}</td><td class="n">${value === null ? "—" : `${number(value)} (${share(value, whole)})`}</td></tr>`;
    return `<tr><td>Зарегистрировались за 30 дней</td><td class="n">${number(steps.registered)}</td></tr>
${row("Прошли онбординг", steps.onboarded)}
${row("Записали хотя бы одно блюдо", steps.loggedMeal)}
${row("Не закончили онбординг", steps.onboarded === null ? null : steps.registered - steps.onboarded)}
${row("Прошли онбординг, но еду не записали", steps.onboardedWithoutMeal)}`;
}

function reportCard(report: Report): string {
    const post = report.postID === null
        ? `<p class="note">Жалоба на профиль</p>`
        : report.postTitle === null
            ? `<p class="note">Пост уже удалён</p>`
            : `<blockquote><b>${escapeHTML(report.postTitle)}</b>${report.postBody ? `<br>${escapeHTML(report.postBody)}` : ""}${report.postHasPhoto ? `<br><span class="note">К посту есть фото</span>` : ""}</blockquote>`;
    return `<div class="card report"><div><b>@${escapeHTML(report.reported)}</b> <span class="note">· пожаловался аккаунт @${escapeHTML(report.reporter)} · ${shortDay(dayOf(report.createdAt))}</span></div>
${report.reason && report.postTitle === null ? `<p>${escapeHTML(report.reason)}</p>` : ""}${post}<div class="note">ID жалобы: <code>${escapeHTML(report.id)}</code></div></div>`;
}

export function renderOverview(o: Overview, usage: UsageSummary): string {
    const { people, activity, subscriptions, trials, reports, newest } = o;
    const missing = "—";
    const warnings = [
        o.failures.length ? `Не ответили: ${o.failures.join(", ")}. Эти цифры сейчас не показаны.` : "",
        o.truncated.length ? `Слишком много строк, посчитаны не все: ${o.truncated.join(", ")}.` : "",
    ].filter(Boolean).map((text) => `<p class="warn">⚠︎ ${text}</p>`).join("");

    const costByDay = new Map(usage.daily.map((d) => [d.day, d.costUSD]));
    const days = people?.signupsByDay ?? activity?.activeByDay;
    const time = new Intl.DateTimeFormat("ru-RU", {
        timeZone: "Europe/Warsaw", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit",
    }).format(o.generatedAt);

    return `<!doctype html>
<html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>Fitgram · Админка</title><style>${CSS}</style></head><body><main>
<header><h1>Fitgram</h1><div class="note">${time}, время польское · <a href="/admin">Обновить</a></div></header>
${warnings}
<section class="tiles">
${tile("Аккаунтов", people ? number(people.total) : missing, people ? `ещё ${number(people.internal)} своих и тестовых не считаем` : "нет данных")}
${tile("Новых за 7 дней", people ? number(people.new7d) : missing, people ? `неделей раньше: ${number(people.newPrevious7d)}` : "нет данных")}
${tile("Активных за 7 дней", activity ? number(activity.active7d) : missing, activity ? `за сутки ${number(activity.active24h)}, за 30 дней ${number(activity.active30d)}` : "нет данных")}
${tile("Подписок Pro", subscriptions ? number(subscriptions.active) : missing, subscriptions ? `месяц ${number(subscriptions.monthly)}, год ${number(subscriptions.yearly)}, закончились ${number(subscriptions.ended)}${trials ? `; на пробном ${number(trials.active)}` : ""}` : "нет данных")}
${tile("ИИ за 30 дней", usd(usage.last30d.costUSD), `запросов: ${number(usage.last30d.requests)}`)}
${tile("Открытых жалоб", reports ? number(reports.length) : missing, reports ? (reports.length ? "разобрать ниже" : "всё чисто") : "нет данных")}
</section>

<h2>Люди за 30 дней</h2>
<section class="two">
${people ? dailyChart("Новые аккаунты", people.signupsByDay) : `<div class="card">${NO_DATA}</div>`}
${activity ? dailyChart("Активные люди", activity.activeByDay) : `<div class="card">${NO_DATA}</div>`}
</section>
<section class="two">
<div class="card"><h3>Возвращаются ли</h3>${activity ? retentionTable(activity.retention) : NO_DATA}
<p class="note">Считаем, если человек что-то записал, спросил ИИ или выложил пост. Если человек только открыл приложение, этого не видно. Удалённые аккаунты сюда не попадают, поэтому реальные доли ниже.</p></div>
<div class="card"><h3>Первый шаг</h3>${activity ? `<table><tbody>
${firstStepRows(activity.firstSteps)}
<tr><td>Постов за 30 дней</td><td class="n">${o.posts30d === null ? missing : number(o.posts30d)}</td></tr>
</tbody></table>` : NO_DATA}
${people ? `<p class="note">Вход: ${people.byProvider.map((p) => `${escapeHTML(PROVIDERS[p.provider] ?? p.provider)} ${number(p.count)}`).join(", ") || "пока никого"}</p>` : ""}</div>
</section>

<h2>Пробный период Pro</h2>
<section class="two">
${trials ? dailyChart("Взяли пробный за день", trials.startedByDay) : `<div class="card">${NO_DATA}</div>`}
<div class="card"><h3>Сейчас на пробном</h3>${trials ? `<div class="big">${number(trials.active)}</div><table><tbody>
<tr><td>Брали за всё время</td><td class="n">${number(trials.active + trials.finished)}</td></tr>
<tr><td>Уже закончился</td><td class="n">${number(trials.finished)}</td></tr>
<tr><td>Купили после пробного</td><td class="n">${number(trials.bought)}${trials.finished ? ` (${share(trials.bought, trials.finished)})` : ""}</td></tr>
</tbody></table>` : NO_DATA}</div>
</section>

<h2>Жалобы</h2>
${reports ? (reports.map(reportCard).join("") || `<div class="card"><p class="empty">Открытых жалоб нет.</p></div>`) : `<div class="card">${NO_DATA}</div>`}
${reports?.length ? `<p class="note">Удалить пост или закрыть жалобу можно в Supabase, готовые запросы лежат в <code>supabase/scripts/moderation_queue.sql</code>.</p>` : ""}

<h2>Последние регистрации</h2>
<div class="card scroll">${newest ? `<table><thead><tr><th>Дата</th><th>Ник</th><th>Вход</th><th>Онбординг</th><th class="n">Дней с едой</th><th>Активность</th><th>Pro</th></tr></thead><tbody>${newest.map((a) =>
        `<tr><td>${shortDay(dayOf(a.createdAt))}</td><td>${a.username ? `@${escapeHTML(a.username)}` : `<span class="note">без ника</span>`}</td><td>${escapeHTML(PROVIDERS[a.provider] ?? a.provider)}</td><td>${a.onboarded === null ? "?" : a.onboarded ? "Да" : "Нет"}</td><td class="n">${number(a.mealDays)}</td><td>${a.lastActiveDay ? shortDay(a.lastActiveDay) : "—"}</td><td>${a.isPro ? "Да" : "—"}</td></tr>`
    ).join("") || `<tr><td colspan="7">Пока никого</td></tr>`}</tbody></table>` : NO_DATA}</div>

<h2>ИИ за 30 дней</h2>
<section class="two">
${days ? dailyChart("Расходы по дням (UTC)", days.map(({ day }) => ({ day, count: costByDay.get(day) ?? 0 })), (v) => `$${v.toFixed(3)}`) : `<div class="card">${NO_DATA}</div>`}
<div class="card"><h3>На что уходит</h3><table><thead><tr><th>Функция</th><th class="n">Запросов</th><th class="n">Цена</th></tr></thead><tbody>${usage.byEndpoint.map((row) =>
        `<tr><td>${escapeHTML(AI_FEATURES.find(([key]) => row.label.includes(key))?.[1] ?? row.label)}</td><td class="n">${number(row.requests)}</td><td class="n">$${row.costUSD.toFixed(3)}</td></tr>`
    ).join("") || `<tr><td colspan="3">Пока пусто</td></tr>`}</tbody></table>
<p class="note"><a href="/admin/dashboard">Подробно: токены, скорость, модели</a></p></div>
</section>
<footer class="note">Страница только показывает данные, изменить здесь ничего нельзя. Срок подписки обновляется, когда человек открывает приложение, поэтому продление может появиться с задержкой. Пробный период входит в «Подписок Pro», а данные о нём приходят прямо от Apple. Выручка: в RevenueCat и App Store Connect.</footer>
</main></body></html>`;
}

const CSS = `
:root{color-scheme:light dark;--bg:#f5f1e8;--card:#fffefa;--line:#e6dfd1;--ink:#171a1c;--muted:#5f6366;--mark:#d9661f;--warn:#8a3b00}
@media(prefers-color-scheme:dark){:root{--bg:#15181a;--card:#1d2124;--line:#33393d;--ink:#f7f5ef;--muted:#a5aba7;--mark:#e6752e;--warn:#f4a774}}
*{box-sizing:border-box}body{margin:0;padding:28px 20px 56px;background:var(--bg);color:var(--ink);font:15px/1.45 -apple-system,BlinkMacSystemFont,system-ui,sans-serif}
main{max-width:1080px;margin:0 auto}header{display:flex;justify-content:space-between;align-items:baseline;gap:12px;flex-wrap:wrap}
h1{font-size:26px;margin:0}h2{font-size:18px;margin:32px 0 12px}h3{font-size:15px;margin:0 0 12px}
a{color:inherit}.note{color:var(--muted);font-size:13px}.warn{color:var(--warn);font-weight:600}.empty{color:var(--muted);margin:0}
.tiles{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-top:20px}.two{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin-bottom:12px}
.card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:16px;min-width:0}.scroll{overflow-x:auto}.report{margin-bottom:12px}
.big{font-size:48px;font-weight:700;line-height:1.1;margin-bottom:10px}.label{font-size:13px;color:var(--muted)}.value{font-size:30px;font-weight:700;line-height:1.25}
table{width:100%;border-collapse:collapse}th,td{text-align:left;padding:7px 10px 7px 0;border-bottom:1px solid var(--line)}th{font-size:13px;font-weight:500;color:var(--muted)}
tr:last-child td{border-bottom:0}.n{text-align:right;padding-right:0;padding-left:10px;font-variant-numeric:tabular-nums;white-space:nowrap}
.scroll .n{padding-right:24px}
.plot{position:relative;border-top:1px dashed var(--line);border-bottom:1px solid var(--muted);height:130px}.max{position:absolute;right:0;top:-20px;font-size:12px;color:var(--muted)}
.bars{display:flex;gap:2px;height:100%}.slot{flex:1;min-width:0;display:flex;align-items:flex-end;justify-content:center;position:relative;outline:0}
.slot i{display:block;width:100%;max-width:24px;background:var(--mark);border-radius:4px 4px 0 0}.slot:hover,.slot:focus-visible{background:var(--line)}
.slot:hover::after,.slot:focus-visible::after{content:attr(data-tip);position:absolute;bottom:calc(100% + 4px);left:50%;transform:translateX(-50%);background:var(--ink);color:var(--card);padding:4px 8px;border-radius:6px;font-size:12px;white-space:nowrap;z-index:1}
.slot.start::after{left:0!important;transform:none!important}.slot.end::after{left:auto!important;right:0;transform:none!important}
.axis{display:flex;justify-content:space-between;font-size:12px;color:var(--muted);margin-top:4px}details{margin-top:10px;font-size:13px}summary{cursor:pointer;color:var(--muted)}
blockquote{margin:10px 0;padding:10px 12px;background:var(--bg);border-radius:8px;overflow-wrap:anywhere}code{font-size:12px}footer{margin-top:28px;max-width:75ch}
@media(max-width:760px){body{padding:20px 14px 40px}.tiles{grid-template-columns:1fr 1fr}.two{grid-template-columns:1fr}.value{font-size:26px}}`;
