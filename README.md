# Setup AgentShield GitHub Action

[![GitHub Marketplace](https://img.shields.io/badge/Marketplace-Setup%20AgentShield-blue?logo=github&style=for-the-badge)](https://github.com/marketplace/actions/setup-agentshield)
[![npm version](https://img.shields.io/npm/v/@ritualdev-lab/agentshield.svg?style=for-the-badge&color=00F59B)](https://www.npmjs.com/package/@ritualdev-lab/agentshield)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](https://opensource.org/licenses/MIT)
[![SOC 2 / DPDP Compliant](https://img.shields.io/badge/Security-Air--Gapped%20Zero--Leak-00F59B?style=for-the-badge)](https://ritualdev.in/trust)

### Zero-Friction 30-Second Action Snippet

```yaml
- uses: RitualDev-Lab/setup-agentshield@v1
```

<p align="center">
  <img src="assets/demo.gif" alt="Setup AgentShield GitHub Action Demo" width="820" />
</p>

> 7-second terminal demo (see [`assets/demo.tape`](assets/demo.tape)): Installing AgentShield in GitHub Actions to catch leaked tokens and verify sandbox policy before merge.

### Hard Benchmarks: Before vs After

| GitHub Actions Job | Unprotected CI Runner | With `setup-agentshield` | Defense Guarantee |
| :--- | :---: | :---: | :---: |
| **AI-generated PR diffs** | No secret-entropy check | **Zero-leak scan + SARIF annotation** | **0 accidental API keys merged** |
| **Host air-gapped verification** | External telemetry risk | **`AGENTSHIELD_AIR_GAPPED=1` offline gate** | **Zero outbound runner calls** |
| **Runner compatibility** | OS-specific shell glue | **Cross-platform (`ubuntu`, `macos`, `windows`)** | **1 action line setup** |


Enterprise-grade Zero-Leak Secret Defense & Sandbox GitHub Action for Autonomous AI Coding Agents (Claude Code, Cursor, Windsurf, Aider, OpenHands).

---

## 🚀 Quickstart

Add `RitualDev-Lab/setup-agentshield` to your GitHub Actions workflow:

```yaml
name: AI Agent PR Security Gate

on:
  pull_request:
    branches: [main, master]
  push:
    branches: [main, master]

jobs:
  agent-shield-check:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout Repository
        uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '20'

      - name: Setup AgentShield Defense
        uses: RitualDev-Lab/setup-agentshield@v1
        with:
          version: 'latest'
          air-gapped: 'true'
          check-leaks: 'true'
```

---

## ⚙️ Inputs

| Input | Description | Required | Default |
| :--- | :--- | :---: | :---: |
| `version` | Package version of `@ritualdev-lab/agentshield` to install | No | `latest` |
| `air-gapped` | Force 100% offline isolation (`AGENTSHIELD_AIR_GAPPED=1`), blocking all external network requests | No | `true` |
| `strict-level` | Enforcement mode (`audit`, `redact`, `terminate`) | No | `redact` |
| `check-leaks` | Automatically execute `agentshield ci --enforce` and fail the build if unmasked secrets are committed | No | `false` |

---

## 📤 Outputs

| Output | Description |
| :--- | :--- |
| `agentshield-version` | The resolved semantic version of AgentShield installed on the CI runner. |
| `scan-status` | Result of the automated workspace leak check (`passed`, `failed`, or `skipped`). |

---

## 🛡️ Autonomous Agent Sandboxing Workflow

If your CI pipeline runs automated AI code generation agents (e.g., Aider, Claude Code, auto-fix bots):

```yaml
jobs:
  run-ai-coder:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup AgentShield
        uses: RitualDev-Lab/setup-agentshield@v1

      - name: Execute Autonomous Agent Under Sandbox
        env:
          OPENAI_API_KEY: ${{ secrets.OPENAI_API_KEY }}
          AWS_SECRET_ACCESS_KEY: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
        run: |
          # AgentShield wraps the agent execution, intercepting any attempt
          # to dump /proc/self/environ, echo raw tokens, or exfiltrate .env
          agentshield wrap --strict -- npx aider --message "Refactor auth controller"
```

---

## 🏛️ Enterprise Trust & Compliance

AgentShield is architected for defense-in-depth and compliance:
- **Zero Cloud Exfiltration**: Runs 100% locally with `AGENTSHIELD_AIR_GAPPED=1`.
- **Statutory Alignment**: Pre-built controls for **India DPDP Act 2023**, **EU GDPR Article 32**, and **SOC 2 Type II**.
- **Interactive Playground**: Test evasion vectors live in the browser at [ritualdev.in/playground](https://ritualdev.in/playground).
- **Vendor Assessment Packet**: View SIG Lite controls and architecture whitepaper at [ritualdev.in/trust](https://ritualdev.in/trust).

---

## 🏢 Zero-Touch MDM & Org-Wide Fleet Rollout (30–500 Developers)

Roll out **AgentShield**, **DBShield**, and **ctxguard** across every developer laptop with **no manual `login` commands**, using a read-only `shld_dev_...` enrollment token generated in [ritualdev.in/cloud](https://ritualdev.in/cloud):

| Platform | System MDM Path | Script |
| :--- | :--- | :--- |
| **macOS (Jamf / Kandji / Mosyle)** | `/etc/ritualdev/enroll.json` | [`mdm/macos-jamf-kandji-enroll.sh`](mdm/macos-jamf-kandji-enroll.sh) |
| **Windows (Microsoft Intune)** | `%ProgramData%\RitualDev\enroll.json` | [`mdm/windows-intune-enroll.ps1`](mdm/windows-intune-enroll.ps1) |
| **Linux / DevContainers** | `/etc/ritualdev/enroll.json` | [`mdm/linux-fleet-enroll.sh`](mdm/linux-fleet-enroll.sh) |

**Org-Wide GitHub Actions Snippet:**

```yaml
- uses: RitualDev-Lab/setup-agentshield@v1
  with:
    org-id: ${{ vars.RITUALDEV_ORG_ID }}
    token: ${{ secrets.RITUALDEV_ENROLL_TOKEN }} # shld_dev_... (read-only)
    air-gapped: 'false'
    install-dbshield: 'true'
    install-ctxguard: 'true'
    sync-policy: 'true'
    check-leaks: 'true'
```

---

## 📄 License

MIT © [RitualDev Studio](https://ritualdev.in)

---

---

## 💖 Sponsor & Support

If you find this project valuable, consider supporting our open-source development:

[![Sponsor on Dodo Payments](https://img.shields.io/badge/Sponsor_via_Dodo-Payments-8b5cf6?style=for-the-badge&logo=shield&logoColor=white)](https://checkout.dodopayments.com/buy/pdt_0NpjONGugY5QkrFDUaPva)
[![Interactive Donation Portal](https://img.shields.io/badge/Donation_Portal-Cards%20%7C%20UPI%20%7C%20Apple%20Pay-ff5964?style=for-the-badge&logo=heart&logoColor=white)](https://ritualdev.in/donate)
[![GitHub Sponsors](https://img.shields.io/badge/GitHub_Sponsors-RitualDev--Lab-ea4aaa?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/RitualDev-Lab)

- [**⚡ 1-Click Dodo Payments Checkout**](https://checkout.dodopayments.com/buy/pdt_0NpjONGugY5QkrFDUaPva)
- [**🎁 Interactive Donation Portal**](https://ritualdev.in/donate)
- [**❤️ GitHub Sponsors**](https://github.com/sponsors/RitualDev-Lab)

---

## 🛡️ Community & Governance
- [Code of Conduct](CODE_OF_CONDUCT.md)
- [Contributing Guidelines](CONTRIBUTING.md)
- [Security Policy](SECURITY.md)
- [Accessibility Statement](ACCESSIBILITY.md)
- [License](LICENSE)
