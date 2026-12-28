// Shows what a word of an .ir5f script means when the mouse is over it: the
// engine's own from docs.json (written by tools/write_syntax.gd), and the
// script's classes, methods and variables with the comment above them.
// addons/ir5f/hover.gd does the same for Godot: change both.

const fs = require("fs");
const path = require("path");
const docs = require("./docs.json");
const has = (key) => Object.prototype.hasOwnProperty.call(docs, key);

const CALL_LINES = 30;   // how far above a word its function can start
const CLASS = /^\s*(?:(?:public|protected|private|pack_private|abstract)\s+)*class\s+(\w+)\s*:\s*([\w.]+)/;
const VISIBILITY = /^(?:(?:public|protected|private|pack_private|abstract)\s+)*/;   // the words before a declaration
const OK_COMMENT = /^\s*ok( in this file)?\s*:/;   // it silences a warning
const METHOD = /^\s*(?:(?:public|protected|private|pack_private|abstract)\s+)*(?!else\b)[A-Za-z]\w*(?:\[\])?\s+(\w+)\s*\([^;{]*\)\s*(?:\{|$)/;

// What's known about a word: [{ sig, intro, params... }] (tools/hover_docs.gd)
function entries(lines, line, start, end, folder = "") {
	const text = lines[line];
	const word = text.slice(start, end);
	const whole = text.slice(0, end).match(/[\w.]*$/)[0];   // This.hp, Background.set_fog
	const isGiven = /^\s*=(?!=)/.test(text.slice(end));
	const own = findDeclaration(lines, word);
	const place = findPlace(lines, line);

	if (whole.includes(".")) {
		const [first, second, third] = whole.split(".");
		if (has(whole)) return choose(docs[whole], place);
		if (word === word.toUpperCase() && has(first)) return docs[first];   // Color.RED
		const start = findDeclaration(lines, first);
		if (start && start.sig.replace(VISIBILITY, "").startsWith("enum ")) return [start];   // Phase.CALM
		const packed = third === undefined && findDeclaration(readPack(lines, first, folder), second);   // Petals.Flower
		if (packed) return [packed];
		const afterDot = findAfterDot(lines, whole, word, place);
		if (afterDot.length) return afterDot;
	}
	if (isGiven) {
		const argument = findArgument(lines, line, start, word, place);
		if (argument) return [argument];
	}
	if (own && own.line === line && !has(word)) return [own];
	if (isGiven && has("=" + word)) return choose(docs["=" + word], place);
	if (has(word)) return choose(docs[word], place);
	return own ? [own] : has("=" + word) ? choose(docs["=" + word], place) : [];
}

// The variables that take orders: type -> the "for" of its entries
const HANDLES = { Laser: "laser", Plane: "plane", Decoration: "decoration", StageEffect: "stageeffect" };

// What a word after a dot means: turn isn't the same in beam.turn (a Laser) and
// in Rice.all.turn, nor clear in marks.clear (a list)
function findAfterDot(lines, whole, word, place) {
	const list = has("." + word) ? docs["." + word] : [];
	const own = findDeclaration(lines, whole.split(".").slice(-2)[0]);
	const ofList = list.filter(e => e.for === "list");
	if (ofList.length && own && own.sig.includes("[]")) return ofList;
	const ofHandles = list.filter(e => Object.values(HANDLES).includes(e.for));
	if (!ofHandles.length) return choose(list, place);
	const type = own ? own.sig.replace(VISIBILITY, "").split(" ")[0] : "";
	const ofType = ofHandles.filter(e => e.for === HANDLES[type]);
	if (ofType.length) return ofType;
	const others = list.filter(e => !ofHandles.includes(e));
	return others.length ? choose(others, place) : has(word) ? choose(docs[word], place) : ofHandles;
}

// Of the meanings of a word, the one for this place of the script
function choose(list, place) {
	for (const wanted of [place, ""]) {
		const here = list.filter((e) => (e.for || "") === wanted);
		if (here.length) return here;
	}
	return list;
}

// The place a line is in: "steps" (a bullet's main), "event" (its on_burst, its
// on_bounce), "player" (a shot type, a bomb, their shots), or ""
function findPlace(lines, line) {
	let method = "";
	for (let n = line; n >= 0; n--) {
		const found = lines[n].match(CLASS);
		if (!found) {
			const started = lines[n].match(METHOD);
			if (!method && started) method = started[1];
			continue;
		}
		let kind = found[2];
		for (let up = 0; up < 10; up++) {   // up to the engine's class
			const parent = findDeclaration(lines, kind);
			const next = parent && parent.sig.match(CLASS);
			if (!next) break;
			kind = next[2];
		}
		if (["ShotType", "Bomb", "PlayerShot"].includes(kind)) return "player";
		if (kind !== "Bullet" && !kind.includes(".")) return "";
		if (method === "main" && kind === "Bullet") return "steps";
		return /^on_/.test(method) ? "event" : "";
	}
	return "";
}

// speed in Rice.fire(0deg, speed=2px): what the function says about it
function findArgument(lines, line, column, word, place) {
	const before = lines.slice(Math.max(0, line - CALL_LINES), line).join("\n") + "\n" + lines[line].slice(0, column);
	let depth = 0;
	for (let i = before.length - 1; i >= 0; i--) {
		if (before[i] === ")") depth++;
		else if (";{}".includes(before[i])) return null;
		else if (before[i] === "(" && --depth < 0) {
			const whole = before.slice(0, i).match(/[\w.]*$/)[0];
			const name = whole.split(".").pop();
			let known = has(whole) ? docs[whole] : findAfterDot(lines, whole, name, place);
			if (!known.length) known = has(name) ? docs[name] : [];   // This.boss.say: say
			for (const entry of choose(known, place)) {
				const param = entry.params.find((p) => p[0].split(" = ")[0].split(" ")[1] === word);
				if (param) return { sig: param[0], in: "For " + name, intro: [["text", param[1]]] };
			}
			return null;
		}
	}
	return null;
}

// The lines of a pack this script uses, by its name. folder: the script's
function readPack(lines, name, folder) {
	const result = [];
	for (const text of lines) {
		const used = text.match(/^\s*use\s+pack\s+["'](\w+)["']/);
		if (!used || !folder) continue;
		for (let at = folder; ; at = path.dirname(at)) {   // the project is somewhere above
			const dir = path.join(at, "ecl", "packs", used[1]);
			try {
				if (JSON.parse(fs.readFileSync(path.join(dir, "pack.json"), "utf8")).name === name) {
					for (const file of fs.readdirSync(dir).filter((f) => f.endsWith(".ir5f"))) {
						result.push(...fs.readFileSync(path.join(dir, file), "utf8").split(/\r?\n/));
					}
				}
				break;
			} catch {
				if (path.dirname(at) === at) break;
			}
		}
	}
	return result;
}

// Where the script declares a class, an enum, a method or a variable
function findDeclaration(lines, word) {
	const declared = new RegExp(`^\\s*(?:(?:public|protected|private|pack_private|abstract)\\s+)*(?:(?:class|enum|struct|interface)\\s+${word}\\b|(?:const\\s+)?(?!return\\b|class\\b|enum\\b|struct\\b)[A-Za-z]\\w*(?:\\[\\])?\\s+${word}\\s*[=(;])`);
	const n = lines.findIndex((l) => declared.test(l));
	if (n === -1) return null;
	const [code, ...comment] = lines[n].split("//");
	const bare = code.trim().replace(VISIBILITY, "");   // without private...
	const notes = [];
	for (let above = n - 1; above >= 0 && lines[above].trim().startsWith("//"); above--) {
		notes.unshift(lines[above].trim().slice(2).trim());
	}
	if (comment.length && !OK_COMMENT.test(comment.join("//"))) notes.push(comment.join("//").trim());
	if (/^(enum|struct|interface) /.test(bare)) {   // with its values, maybe on several lines
		let sig = code.trim();
		for (let k = n + 1; k < lines.length && !sig.includes("}"); k++) sig += " " + lines[k].split("//")[0].trim();
		return { sig, in: "", intro: [["text", notes.join(" ")]], params: [], line: n };
	}
	const fields = [];   // a pattern's are its settings: they're shown with it
	if (/^class .*:/.test(bare)) {
		for (const line of lines.slice(n + 1)) {
			const text = line.trim();
			if (!text || text.startsWith("//")) continue;
			if (!/^[^(=]*=.*;/.test(text)) break;
			if (text.split("=")[0].trim().includes(" ") && !text.startsWith("private ")) fields.push([text.split(";")[0], text.includes("//") ? text.slice(text.indexOf("//") + 2).trim() : ""]);
		}
	}
	return { sig: code.split("{")[0].trim(), in: "", intro: [["text", notes.join(" ")]], params: fields, fields: true, line: n };
}

// One entry as Markdown
function toMarkdown(entry) {
	const block = ([kind, text]) => kind === "code" ? "```ir5f\n" + text + "\n```" : text;
	const parts = [];
	if (entry.in) parts.push(`*${entry.in}*`);
	parts.push(block(["code", entry.sig]), ...entry.intro.map(block));
	if (entry.params && entry.params.length) {
		parts.push(`**${entry.fields ? "Fields" : "Parameters"}**`, entry.params.map(([sig, text]) => `- \`${sig}\`${text ? ": " + text : ""}`).join("\n"));
	}
	if (entry.more && entry.more.length) parts.push("**Example**", ...entry.more.map(block));
	if (entry.notes && entry.notes.length) parts.push("**Notes**", entry.notes.map((n) => "- " + n).join("\n"));
	if (entry.see) parts.push("**See also**: " + entry.see);
	return parts.filter((p) => p).join("\n\n");
}

// Test for a place inside a comment or a string
function isText(text, column) {
	const pieces = /\/\/.*|\/\*.*?(?:\*\/|$)|"(?:\\.|[^"\\])*"?|'(?:\\.|[^'\\])*'?/g;
	for (const m of text.matchAll(pieces)) {
		if (column >= m.index && column < m.index + m[0].length) return true;
	}
	return false;
}

function activate(context) {
	const vscode = require("vscode");
	context.subscriptions.push(vscode.languages.registerHoverProvider("ir5f", {
		provideHover(document, position) {
			const range = document.getWordRangeAtPosition(position, /[A-Za-z_]\w*/);
			const lines = document.getText().split(/\r?\n/);
			if (!range || isText(lines[position.line], range.start.character)) return null;
			const found = entries(lines, position.line, range.start.character, range.end.character, path.dirname(document.fileName));
			return found.length ? new vscode.Hover(found.map((e) => new vscode.MarkdownString(toMarkdown(e))), range) : null;
		},
	}));
}

module.exports = { activate, entries, isText, toMarkdown };
