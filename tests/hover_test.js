// The hover help of the VS Code extension says the same as Godot's
// (addons/ir5f/hover.gd), on the same cases: node tests/hover_test.js

const path = require("path");
const { entries, toMarkdown } = require("../tools/vscode-ir5f/extension.js");
const { script, cases } = require("./hover_cases.json");

const FOLDER = path.join(__dirname, "..", "ecl", "cards");   // where the script would be, to find its packs
let failures = 0;
for (const [line, asked, wanted] of cases) {
	const start = script[line].indexOf(asked);
	const word = asked.match(/^\w+/)[0];
	const answer = entries(script, line, start, start + word.length, FOLDER).map(toMarkdown).join("\n");
	if (wanted === "" ? answer !== "" : !answer.includes(wanted)) {
		failures++;
		console.log(`FAILED: ${asked} of line ${line} should say "${wanted}", says "${answer}"`);
	}
}
console.log(failures ? `${failures} FAILURE(S)` : `ok, ${cases.length} words`);
process.exit(failures ? 1 : 0);
