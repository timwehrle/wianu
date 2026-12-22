import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ESLint } from 'eslint';

// The in-memory component is outside the TypeScript project.
const overrideConfig = {
	languageOptions: { parserOptions: { projectService: false } }
};

const filePath = 'src/LintExample.svelte';

test('Svelte scripts separate multiline declarations and group short ones', async () => {
	const source = `<script lang="ts">
	const items = $derived([
		1,
		2
	]);
	const first = items[0];
	const second = items[1];
</script>

<p>{first} {second}</p>`;

	const [result] = await new ESLint({ overrideConfig, fix: true }).lintText(
		source,
		{
			filePath
		}
	);

	assert.equal(result.output, source.replace(']);\n', ']);\n\n'));
});

test('Svelte markup rejects conflicting and unknown Tailwind utilities', async () => {
	const [result] = await new ESLint({ overrideConfig }).lintText(
		'<div class="p-2 p-4 invalid-probe-class"></div>',
		{ filePath }
	);

	const rules = result.messages.map((message) => message.ruleId);

	assert.ok(rules.includes('better-tailwindcss/no-conflicting-classes'));
	assert.ok(rules.includes('better-tailwindcss/no-unknown-classes'));
});
