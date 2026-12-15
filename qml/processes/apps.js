.pragma library

// The Apps mode: processes of one app (same `app` key) as a single row.

function byApp(processes) {
    const groups = new Map();
    for (const p of processes) {
        if (!groups.has(p.app))
            groups.set(p.app, []);
        groups.get(p.app).push(p);
    }
    return groups;
}

// One row for a whole app: the totals over its oldest process, the one that
// started the others. A single process stays an ordinary row.
function merge(members) {
    if (members.length === 1)
        return members[0];
    const main = members.reduce((a, b) => b.started < a.started || (b.started === a.started && b.pid < a.pid) ? b : a);
    const pids = new Set(members.map(p => p.pid));
    // Roots were not started by another process of the app: one per running
    // copy of it (three kitty windows opened apart are three).
    const targets = members.map(p => ({ "pid": p.pid, "startedKey": p.startedKey, "root": !pids.has(p.ppid) }));
    const sum = key => members.reduce((total, p) => total + p[key], 0);
    return Object.assign({}, main, {
        "isApp": true,
        "count": members.length,
        "members": targets,
        "instances": targets.filter(target => target.root).length,
        "isKasys": members.some(p => p.isKasys),
        "cpu": sum("cpu"),
        "mem": sum("mem"),
        "threads": sum("threads")
    });
}

// The app with this key as a row, or null once all its processes are gone.
function find(all, app) {
    const members = all.filter(p => p.app === app);
    return members.length > 0 ? merge(members) : null;
}

// `matching` is what the filters leave of `all`. An app shows up when any of
// its processes matches, always with the totals of the whole app. It lists
// its matching processes when opened, or when only some of them match.
function rows(all, matching, compare, opened) {
    const whole = byApp(all);
    const found = byApp(matching);
    const heads = [...found.keys()].map(app => merge(whole.get(app))).sort(compare);
    const out = [];
    for (const head of heads) {
        if (!head.isApp) {
            out.push(head);
            continue;
        }
        const children = found.get(head.app);
        const open = opened[head.app] === true || children.length < head.count;
        out.push(Object.assign({}, head, { "open": open }));
        if (open)
            out.push(...children.sort(compare).map(p => Object.assign({}, p, { "child": true })));
    }
    return { "rows": out, "shown": heads.length, "total": whole.size };
}
