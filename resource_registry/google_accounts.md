# Google authorization

Checked 2026-12-23 UTC. Browser sign-in is user-reported discovery, not a principal or API authorization proof. `o2ctl mcp list` and `mcp://` found no connector; `gcloud` was not on PATH and no `GOOGLE_APPLICATION_CREDENTIALS` binding was present. No credential or private file was opened.

| Principal | Drive/Docs/Sheets | Colab | Cloud/AI Studio |
|---|---|---|---|
| Sam | No authorized read-only connector for this principal | No authorized notebook/runtime surface | No verified OAuth principal, project or billing-tier access |
| Landon | No authorized read-only connector for this principal | No authorized notebook/runtime surface | No verified OAuth principal, project or billing-tier access; earlier Antigravity login is not Cloud access |
| Klaid | No authorized read-only connector for this principal | No authorized notebook/runtime surface | No verified OAuth principal, project or billing-tier access |
| Jaxson | No authorized read-only connector for this principal | No authorized notebook/runtime surface | No verified OAuth principal, project or billing-tier access |

Least privilege: connect only the named project folder/notebooks with read-only sharing for each intended principal. For Cloud, authorize only the relevant project's read-only service, quota and billing-tier metadata. Prove the exact adapter key-to-project binding in [AI Studio API keys](https://aistudio.google.com/api-keys) and show that project's current Free Tier status using [AI Studio Projects](https://aistudio.google.com/projects), without displaying the key. See Google's [key/project binding](https://aistudio.google.com/docs/api-key#google-cloud-projects) and [billing status](https://aistudio.google.com/docs/billing#verify-billing). The single Gemini keyring item is not attributed to any listed principal. Do not rotate accounts or combine quotas.
