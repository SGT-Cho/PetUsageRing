# Security

This helper reads local Codex Desktop files under `~/.codex` and, unless
disabled with `--no-live-usage`, uses the local Codex access token only to
request:

```text
https://chatgpt.com/backend-api/wham/usage
```

It does not require an OpenAI API key and does not upload pet images,
screenshots, prompts, repositories, or spritesheets.

The settings page is served only on `127.0.0.1` with a random session token.
