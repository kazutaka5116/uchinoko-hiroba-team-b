// ESLint の設定。ルールは最小限から始めている（JavaScript と TypeScript の推奨ルール）
// 見た目は Prettier に任せるので、Prettier とぶつかるルールは eslint-config-prettier で切っている
import js from '@eslint/js'
import { defineConfig, globalIgnores } from 'eslint/config'
import prettier from 'eslint-config-prettier'
import globals from 'globals'
import tseslint from 'typescript-eslint'

export default defineConfig([
  globalIgnores(['reports/', '.tmp/']),
  {
    files: ['**/*.{ts,js}'],
    extends: [js.configs.recommended, tseslint.configs.recommended],
    languageOptions: { globals: globals.node },
  },
  prettier,
])
