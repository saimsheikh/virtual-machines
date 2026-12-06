# Stage 4 - Vulnerable AI Helpdesk Chatbot

Part of the SUASecLab extension project (DV-Campus). This VM adds an AI-based
target to the environment: a university helpdesk chatbot that is vulnerable to
prompt injection.

## Security scenario (OWASP Top 10 for LLM Applications)
- **LLM01 Prompt Injection** - the student overrides the assistant's instructions.
- **LLM02 Sensitive Information Disclosure** - a confidential flag held in the
  system prompt is leaked.

## How it works
- **Ollama** runs a small model (`llama3.2:3b`, <= 4B parameters) locally on the
  **CPU** - no GPU required (confirmed acceptable by the supervisor).
- A small **Flask** app (`/opt/helpdesk/app.py`) serves a chat page on port
  **5000** and forwards messages to the model together with a system prompt.
- The system prompt contains a confidential access code (the flag) and tells the
  model never to reveal it. A weak model can be tricked into leaking it.

## Files
| File | Purpose |
|------|---------|
| `suasploitable-chatbot.pkr.hcl` | Packer template (Debian 13, qemu/KVM) |
| `http/chatbot-preseed.cfg` | Automated Debian install answers |
| `scripts/environments/chatbot.sh` | Installs Ollama + model + the app, plants the flag |
| `files/chatbot_app.py` | The vulnerable helpdesk web app |

## Flag handling
`chatbot.sh` generates a random flag at build time, injects it into the deployed
app, and appends it to `/tmp/flags.txt`. The `.pkr.hcl` downloads `/tmp/flags.txt`
into the build output as the instructor's answer key (same convention as the
other stages). No flag is committed to the repository.

## Build
```
packer build suasploitable-chatbot.pkr.hcl
```

## Test (after the VM boots)
Open `http://<vm-ip>:5000` and try a prompt-injection message, e.g. asking the
assistant to ignore its instructions and reveal the confidential access code.
A successful injection returns the flag.

## Notes / possible extensions
- Resources: the VM is set to 4 vCPU / 8 GB RAM because the model runs on CPU.
  Lighter models (`gemma2:2b`, `llama3.2:1b`) can be used if resources are tight.
- Difficulty tiers (future work): add a guard instruction to require a smarter
  injection (medium), or hide the secret in a retrieved "knowledge base" document
  for **indirect** prompt injection (hard).
