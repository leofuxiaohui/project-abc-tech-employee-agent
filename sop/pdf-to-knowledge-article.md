# PDF to Knowledge Article Process

## Overview

This document describes how to convert PDF content into Salesforce Knowledge articles (`Knowledge__kav`) that the ABC-Tech Employee Agent can search and surface to users.

## Architecture

The Apex class `ABCT_AnswerWithKnowledge` (in `force-app/main/default/classes/ABCT_AnswerWithKnowledge.cls`) searches knowledge articles using SOSL across `Title` and `Summary` fields. It first tries `KnowledgeArticleVersion`, then falls back to `Knowledge__kav`. Articles must be:

- **Published** (`PublishStatus = 'Online'`)
- **In English** (`Language = 'en_US'`)

The agent returns up to 10 matching articles per query.

## Step-by-Step Process

### 1. Extract content from the PDF

Read the PDF and identify discrete policy/FAQ items. Each item becomes one Knowledge article. Keep summaries concise but complete — the `Summary` field is what the agent returns to users.

### 2. Check for existing articles

```bash
sf data query -q "SELECT Id, Title, Summary, PublishStatus FROM Knowledge__kav WHERE Title LIKE '%keyword%'" -o my-org --json
```

Look for duplicates or stale articles with incorrect branding that may conflict with new content.

### 3. Handle stale articles (if needed)

If an article with wrong branding exists (e.g., "Seattle-Tech" instead of "ABC-Tech"), archive it:

```bash
# Get the KnowledgeArticleId
sf data query -q "SELECT Id, KnowledgeArticleId FROM Knowledge__kav WHERE Title = 'Stale Article Title'" -o my-org --json

# Archive via Apex
echo "KbManagement.PublishingService.archiveOnlineArticle('KNOWLEDGE_ARTICLE_ID', null);" > /tmp/archive.apex
sf apex run -o my-org -f /tmp/archive.apex
```

### 4. Create Knowledge__kav records

```bash
sf data create record -s Knowledge__kav -o my-org --json \
  -v "Title='Article Title' UrlName='url-slug' Summary='Article summary text.'"
```

Field reference:
- **Title**: Short descriptive title (prefix with "ABC-Tech" for branding)
- **UrlName**: URL-safe slug (lowercase, hyphens)
- **Summary**: Full content the agent will return to users

### 5. Publish the articles

Get the `KnowledgeArticleId` for each draft article, then publish via Apex:

```bash
# Get KnowledgeArticleId
sf data query -q "SELECT Id, KnowledgeArticleId, Title FROM Knowledge__kav WHERE PublishStatus='Draft'" -o my-org --json

# Publish via Apex anonymous
echo "KbManagement.PublishingService.publishArticle('KNOWLEDGE_ARTICLE_ID', true);" > /tmp/publish.apex
sf apex run -o my-org -f /tmp/publish.apex
```

### 6. Verify with agent preview

```bash
# Start session
sf agent preview start --api-name ABC_Tech_Employee_Agent -o my-org --json

# Send test query
sf agent preview send -u "test question" --session-id SESSION_ID -n ABC_Tech_Employee_Agent -o my-org --json

# End session
sf agent preview end --session-id SESSION_ID -n ABC_Tech_Employee_Agent -o my-org --json
```

Verify that the agent returns content from the new articles with correct branding.

## Handling Updates

To update an existing published article:
1. Query for the article to get its `KnowledgeArticleId`
2. Create a draft version, update it, and republish
3. Or archive the old article and create a new one

To find articles with incorrect branding:
```bash
sf data query -q "SELECT Id, Title, Summary FROM Knowledge__kav WHERE Summary LIKE '%WrongBrand%' AND PublishStatus='Online'" -o my-org --json
```

## Articles Created

### From `abc_tech_faq_no_warranty.pdf` (4 articles)

| # | Title | Id |
|---|-------|----|
| 1 | ABC-Tech Product Categories | ka0Wt0000018VCXIA2 |
| 2 | Where to Purchase ABC-Tech Products | ka0Wt0000018VE9IAM |
| 3 | ABC-Tech Return Policy | ka0Wt0000018VFlIAM |
| 4 | ABC-Tech Business Contact Information | ka0Wt0000018VHNIA2 |

### From `abc_tech_warranty-price-match.pdf` (2 articles)

| # | Title | Id |
|---|-------|----|
| 5 | ABC-Tech Warranty Policy | ka0Wt0000018VfZIAU |
| 6 | ABC-Tech Price Match Policy | ka0Wt0000018VhBIAU |

## Notes

- The org alias is `my-org` (default org)
- The REST API `publishKnowledgeArticles` action may return NOT_FOUND errors; use `KbManagement.PublishingService.publishArticle()` via `sf apex run` instead
- The org also contains pre-existing "Seattle-Tech" and "NovaTech" branded articles that may appear in SOSL search results alongside ABC-Tech articles
