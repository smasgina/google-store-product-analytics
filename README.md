# Google Store Product Analytics

SQL analysis of real user behavior on Google's online merchandise store, using BigQuery.

## Key findings
- **4.3M events** from **270K visitors** over 92 days (Nov 2020 to Jan 2021)
- **80% of product viewers leave before adding to cart**, about the same on desktop, mobile, and tablet
- Only **4.66%** of product viewers make a purchase
- Only **2.1%** of new visitors return in week 1 (216K new users across 11 weekly cohorts)

## A/B test design
- **Idea:** an "Add to cart" button that stays on screen while scrolling
- **Main metric:** add-to-cart rate within 7 days (baseline 20.15%)
- **Goal:** detect a 10% relative lift (to 22.17%)
- **Size:** 12,888 users (6,444 per group), 5% significance, 80% power
- **Length:** 5 weeks (4 weeks to fill + 1 week of follow-up)
- **Guardrails:** purchase rate and revenue per viewer

## What's in this repo
- `google_store_analytics.sql`: six queries covering the data check, event types, ordered purchase funnel, add-to-cart rate by device and traffic source, weekly retention cohorts, and A/B test sample size

## Data
Google Analytics 4 sample e-commerce dataset, BigQuery Public Datasets:
`bigquery-public-data.ga4_obfuscated_sample_ecommerce`

## Tools
SQL, Google BigQuery, Google Analytics 4
