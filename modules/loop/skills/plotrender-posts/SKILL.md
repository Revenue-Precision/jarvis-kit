---
name: plotrender-posts
description: Make PlotRender social posts (LinkedIn, Instagram, X, Facebook, Reddit, HN) with their image, in pt/es/en/fr/de, or find the ready launch post for a date. Use when asked for a PlotRender post, caption, social image or "this week's posts". Writes only; a person posts by hand.
---

Follow docs/sops/plotrender-posts.md in jarvis-kit step by step. In short: pull the plotrender repo (dev); read docs/MARKETING.md (claims § 9), lib/billing/plans.ts (prices) and docs/marketing/posts/README.md; reuse a ready post from docs/marketing/posts/ when one fits; otherwise write docs/marketing/posts/<id>.md in the same layout with a UTM link (utm_campaign = id) and an image in the house style from a real screenshot. No AI images or videos without a $ estimate and a yes. Commit on jarvis/posts-<id>, PR into dev, never merge, never publish. Give the person the text to paste, the image, the alt text and the link.
