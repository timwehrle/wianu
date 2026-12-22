import prettier from 'eslint-config-prettier';
import path from 'node:path';
import js from '@eslint/js';
import stylistic from '@stylistic/eslint-plugin';
import tailwind from 'eslint-plugin-better-tailwindcss';
import svelte from 'eslint-plugin-svelte';
import { defineConfig, includeIgnoreFile } from 'eslint/config';
import globals from 'globals';
import ts from 'typescript-eslint';

// Stylistic only recognizes statements under standard JS parents. Give each
// Svelte script its own block scope without changing the parser's AST.
const padding = stylistic.rules['padding-line-between-statements'];

const scriptPadding = {
	...padding,
	create(context) {
		const visitors = padding.create(context);

		return {
			...visitors,
			SvelteScriptElement(script) {
				visitors.BlockStatement();

				for (const statement of script.body) {
					visitors[':statement']({ ...statement, parent: script.parent });
				}

				visitors['BlockStatement:exit']();
			}
		};
	}
};

const multilineDeclarations = [
	'multiline-const',
	'multiline-let',
	'multiline-var'
];

const gitignorePath = path.resolve(import.meta.dirname, '.gitignore');

export default defineConfig(
	includeIgnoreFile(gitignorePath),
	js.configs.recommended,
	ts.configs.recommended,
	svelte.configs.recommended,
	{
		files: ['**/*.svelte'],
		extends: [tailwind.configs.correctness],
		settings: {
			'better-tailwindcss': {
				entryPoint: path.resolve(import.meta.dirname, 'src/styles/tailwind.css')
			}
		},
		rules: {
			'better-tailwindcss/no-duplicate-classes': 'error',
			'better-tailwindcss/enforce-canonical-classes': 'error',
			'better-tailwindcss/enforce-consistent-class-order': 'error',
			'better-tailwindcss/no-unknown-classes': [
				'error',
				{
					ignore: [
						'^(admin-field|hero-backdrop|nav-link|page-container|scroll-reveal)$'
					]
				}
			]
		}
	},
	prettier,
	svelte.configs.prettier,
	{
		languageOptions: { globals: { ...globals.browser, ...globals.node } },
		rules: {
			'no-undef': 'off'
		}
	},
	{
		files: ['**/*.svelte', '**/*.svelte.ts', '**/*.svelte.js'],
		languageOptions: {
			parserOptions: {
				projectService: true,
				extraFileExtensions: ['.svelte'],
				parser: ts.parser
			}
		}
	},
	{
		plugins: { local: { rules: { 'script-padding': scriptPadding } } },
		rules: {
			'local/script-padding': [
				'error',
				{ blankLine: 'always', prev: '*', next: 'multiline-block-like' },
				{ blankLine: 'always', prev: 'multiline-block-like', next: '*' },
				{
					blankLine: 'always',
					prev: {
						selector:
							'IfStatement:has(> :matches(ReturnStatement, ThrowStatement))'
					},
					next: '*'
				},
				{ blankLine: 'always', prev: ['const', 'let', 'var'], next: '*' },
				{
					blankLine: 'any',
					prev: ['const', 'let', 'var'],
					next: ['const', 'let', 'var']
				},
				{ blankLine: 'always', prev: multilineDeclarations, next: '*' },
				{ blankLine: 'always', prev: '*', next: multilineDeclarations },
				{ blankLine: 'always', prev: '*', next: 'return' },
				{ blankLine: 'always', prev: 'function', next: '*' }
			],
			curly: ['error', 'all']
		}
	}
);
