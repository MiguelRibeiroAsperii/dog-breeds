# Dog Breeds: architecture and flows

This document explains how the Dog Breeds app is built: which parts exist, what each one is responsible for, and how
they talk to each other at run time. The [README](../README.md) covers installation, tests and the main design
decisions; this document goes one level deeper and follows every user action from the click to the database and back.

The diagrams use [Mermaid](https://mermaid.js.org/), which GitHub and most Markdown viewers draw as pictures.

## Contents

1. [The system at a glance](#1-the-system-at-a-glance)
2. [What is deployed](#2-what-is-deployed)
3. [The components (LWC)](#3-the-components-lwc)
4. [The Apex classes](#4-the-apex-classes)
5. [The data and how it changes shape](#5-the-data-and-how-it-changes-shape)
6. [Run-time flows](#6-run-time-flows)
7. [Error handling](#7-error-handling)
8. [Security](#8-security)
9. [Tests](#9-tests)
10. [File map](#10-file-map)

---

## 1. The system at a glance

The app has three layers. The **browser** shows the page and reacts to the user. **Apex** on the Salesforce server reads
the Dog API and the Dog Breed records. The **Dog API** is an outside, read-only source of breeds.

```mermaid
flowchart LR
  user(["User"])

  subgraph org["Salesforce org"]
    subgraph browser["Browser: Lightning Experience"]
      app["Dog Breeds app"] --> tab["Breed Explorer tab"] --> lwc["dogBreedExplorer<br/>and its child components"]
    end
    subgraph server["Server: Apex"]
      ctrl["DogBreedController"] --> inner["DogBreedPageLoader<br/>DogApiClient<br/>DogBreedRepository"]
    end
    nc["Named Credential<br/>Dog_API"]
    db[("Dog_Breed__c<br/>records")]
  end

  api["Dog API<br/>dogapi.dog/api/v2/breeds"]

  user --> app
  lwc -- "Apex calls (imperative)" --> ctrl
  inner -- "HTTPS GET" --> nc --> api
  inner -- "SOQL and DML in user mode" --> db
```

Three facts shape the whole design:

- **The browser never calls the Dog API directly.** Every request goes through Apex and the Named Credential, so the
  address of the API lives in one place in Setup and the browser has no outside dependency.
- **Breeds from the API are not stored automatically.** The table shows what the API has; a record exists only when the
  user creates it. The "In org" column compares the two on every page load.
- **The Dog API can neither sort nor search.** It sends its list from A to Z, one page at a time. Apex therefore builds
  the Z to A order and the search of all breeds itself, and the browser filters the page on screen (see
  [6.3](#63-sorting-from-z-to-a-inside-apex) and [6.4](#64-searching)).

---

## 2. What is deployed

### 2.1 How the metadata fits together

```mermaid
flowchart TB
  ps["Permission set<br/>Dog_Breed_Manager"]

  app["App<br/>Dog Breeds"]
  t1["Tab: Breed Explorer<br/>(component tab)"]
  t2["Tab: Dog Breeds<br/>(object tab)"]
  cmp["LWC<br/>dogBreedExplorer"]
  obj[("Object<br/>Dog_Breed__c")]
  ctrl["Apex class<br/>DogBreedController"]
  nc["Named Credential Dog_API<br/>https://dogapi.dog/api/v2"]
  ec["External Credential Dog_API<br/>no authentication,<br/>principal Dog_API_Principal"]

  app --> t1 --> cmp
  app --> t2 --> obj
  cmp -- "calls" --> ctrl
  ctrl -- "callouts through" --> nc
  nc -- "authentication defined by" --> ec

  ps -. "app visible" .-> app
  ps -. "tab visible" .-> t1
  ps -. "tab visible" .-> t2
  ps -. "class access" .-> ctrl
  ps -. "read, create, edit, delete<br/>and the custom fields" .-> obj
  ps -. "principal access" .-> ec
```

The permission set is the single place that grants access. Without it a user cannot see the app, cannot call the Apex
class, cannot use the Dog API connection and cannot read or change the records (see [8. Security](#8-security)).

### 2.2 Inventory

| Type                | Name                                     | Role                                                                           |
| ------------------- | ---------------------------------------- | ------------------------------------------------------------------------------ |
| Custom object       | `Dog_Breed__c`                           | One record per breed the user saved; fields in [2.3](#23-the-dog-breed-object) |
| Page layout         | `Dog_Breed__c-Dog Breed Layout`          | The record page: every field, in three sections                                |
| List view           | `Dog_Breed__c.All`                       | The "All" list of the object tab, with the breed columns                       |
| Lightning app       | `Dog_Breeds`                             | The app in the App Launcher with the two tabs; users cannot reorder its tabs   |
| Content asset       | `dog_breeds_app_icon`                    | The app logo                                                                   |
| Tab (component)     | `Breed_Explorer`                         | Opens `dogBreedExplorer` as a full page                                        |
| Tab (object)        | `Dog_Breed__c`                           | The standard list and record pages of the object                               |
| LWC                 | `dogBreedExplorer`                       | The page: state, Apex calls, toasts                                            |
| LWC                 | `dogBreedTable`                          | `lightning-datatable` with one custom column type                              |
| LWC                 | `dogBreedPagination`                     | The footer: Previous, Next, page field                                         |
| LWC                 | `dogBreedUtils`                          | Shared functions (error text, toasts, search rule); no template                |
| Apex                | `DogBreedController`                     | The only class the browser calls; holds the data classes                       |
| Apex                | `DogBreedPageLoader`                     | Builds the page asked for: A to Z, Z to A, or search results                   |
| Apex                | `DogApiClient`                           | Callout to the Dog API and JSON parsing                                        |
| Apex                | `DogBreedRepository`                     | Queries, creates and deletes `Dog_Breed__c` records                            |
| Apex                | `DogBreedErrors`                         | Builds the exceptions sent to the browser                                      |
| Apex (tests)        | five test classes, `DogBreedTestSupport` | See [9. Tests](#9-tests)                                                       |
| Static resources    | `DogApiFirstPage`, `DogApiLastPage`      | Saved Dog API answers used by the Apex tests                                   |
| External Credential | `Dog_API`                                | No authentication; one named principal, `Dog_API_Principal`                    |
| Named Credential    | `Dog_API`                                | The address `https://dogapi.dog/api/v2`, used as `callout:Dog_API`             |
| Permission set      | `Dog_Breed_Manager`                      | Grants everything above to a user                                              |

### 2.3 The Dog Breed object

| Label                 | API name                   | Type                     | Filled from the Dog API                       |
| --------------------- | -------------------------- | ------------------------ | --------------------------------------------- |
| Breed Name            | `Name`                     | Text (80)                | `attributes.name`                             |
| Description           | `Description__c`           | Long text area (5,000)   | `attributes.description`                      |
| Average Lifespan      | `Average_Lifespan__c`      | Number (3, 0)            | midpoint of `attributes.life`, whole years    |
| Male Average Weight   | `Male_Average_Weight__c`   | Number (5, 1)            | midpoint of `attributes.male_weight`, kg      |
| Female Average Weight | `Female_Average_Weight__c` | Number (5, 1)            | midpoint of `attributes.female_weight`, kg    |
| Hypoallergenic        | `Hypoallergenic__c`        | Checkbox (default false) | `attributes.hypoallergenic`; missing is false |
| Origin                | `Origin__c`                | Text (80)                | `attributes.origin.country`                   |
| External Id           | `External_Id__c`           | Text (50)                | `data[].id`; required, unique, external id    |

`External_Id__c` is the key that links a table row to its record. It is unique and case-sensitive, so the same breed
can never be saved twice, and a name change in the API does not break the link. The sharing model of the object is
public read/write inside the org.

The permission set lists six fields. `Name` is a standard field and `External_Id__c` is required, and Salesforce does
not take field permissions for either: users who can create a record can always fill them.

The page layout is part of the source, so "Navigate to record" opens a record page that shows every field in any org
the app is deployed to: the name, origin, hypoallergenic flag and Dog API id, then lifespan and weights, then the
description.

---

## 3. The components (LWC)

### 3.1 The page and its components

What the user sees, from top to bottom, and which component draws each part:

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ Breed Explorer   (page header drawn by Lightning for the tab)                │
│ ┌ lightning-card: Dog Breeds ──────────────────────────────────────────────┐ │
│ │ [!] error banner ............ [Try again]   (after a failed load)        │ │
│ │ [ Filter this page by breed name            ]  [ ] Search all breeds     │ │
│ │ 283 breeds available ... [+ Create selected (n)] [Delete selected (n)]   │ │
│ │ ┌ c-dog-breed-table ───────────────────────────────────────────────────┐ │ │
│ │ │ [ ] Breed Name ^ | Description     | Lifespan | ... | In org | v     │ │ │
│ │ │ [ ] Affenpinscher| The Affenpin... |    15    | ... |   ✓    | v     │ │ │
│ │ └──────────────────────────────────────────────────────────────────────┘ │ │
│ │ (empty-state text when there is no breed to show)                        │ │
│ ├ card footer: c-dog-breed-pagination ─────────────────────────────────────┤ │
│ │              [< Previous]   Page [ 1 ] of 29   [Next >]                  │ │
│ │              (message when the typed page is not valid)                  │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│ While a request runs, the spinner covers the card body.                      │
└──────────────────────────────────────────────────────────────────────────────┘
```

How the components are put together:

```mermaid
flowchart LR
  tab["Breed Explorer tab"] --> exp["c-dog-breed-explorer<br/>(the page)"]
  exp -- "contains" --> table["c-dog-breed-table"]
  exp -- "contains, in the card footer" --> footer["c-dog-breed-pagination"]
  exp -. "imports getErrorMessage,<br/>showToast, matchesSearch" .-> utils["c/dogBreedUtils"]
  table -. "custom column type<br/>breedDescription" .-> tpl["breedDescription.html<br/>(cell layout)"]
```

| Component            | Owns                                   | Knows about Apex | Knows about the Dog API |
| -------------------- | -------------------------------------- | ---------------- | ----------------------- |
| `dogBreedExplorer`   | All the state of the page              | Yes              | No (only Apex does)     |
| `dogBreedTable`      | Nothing; it is a datatable with a type | No               | No                      |
| `dogBreedPagination` | Only its own validation message        | No               | No                      |
| `dogBreedUtils`      | Nothing; it exports three functions    | No               | No                      |

`dogBreedExplorer` is the only exposed component (`lightning__Tab`, `lightning__AppPage`, `lightning__HomePage`); the
other three are internal (`isExposed` false).

### 3.2 How the components talk: properties down, events up

The explorer owns the state and passes it down as properties. The children never change that state; they report what
the user did with events, and the explorer decides what happens.

```mermaid
flowchart LR
  exp["dogBreedExplorer<br/>(owns the state)"]
  table["dogBreedTable"]
  footer["dogBreedPagination"]

  exp -- "data, columns, selected-rows,<br/>sorted-by, sorted-direction" --> table
  table -- "sort, rowaction, rowselection" --> exp
  exp -- "current-page, last-page, is-loading" --> footer
  footer -- "gotopage (detail: page number)" --> exp
```

| From → to             | Name                   | Content                                   | What the explorer does                        |
| --------------------- | ---------------------- | ----------------------------------------- | --------------------------------------------- |
| table → explorer      | `sort`                 | `fieldName`, `sortDirection`              | `handleSort`: loads page 1 in the new order   |
| table → explorer      | `rowaction`            | `action.name`, `row`                      | `handleRowAction`: create, delete or navigate |
| table → explorer      | `rowselection`         | `selectedRows`                            | `handleRowSelection`: keeps the ticked ids    |
| footer → explorer     | `gotopage`             | the page number                           | `handleGoToPage`: loads that page             |
| search box → explorer | `change`               | the input's value                         | `handleSearchChange`: filters the page        |
| search box → explorer | `commit`               | the input's value                         | `handleSearchCommit`: searches all breeds     |
| checkbox → explorer   | `change`               | the box is ticked or not                  | `handleSearchScopeChange`                     |
| explorer → page       | `lightning__showtoast` | variant, title, message (via `showToast`) | Lightning shows the toast                     |

### 3.3 The state of the explorer

| Field             | Meaning                                                           | Changed by                                                       |
| ----------------- | ----------------------------------------------------------------- | ---------------------------------------------------------------- |
| `rows`            | The breeds of the page, each with an extra `inOrg` flag           | a successful `loadPage`                                          |
| `visibleRows`     | The rows the table shows: `rows` less those the page filter hides | `updateVisibleRows`                                              |
| `totalRecords`    | All breeds of the API, or the number of matches during a search   | a successful `loadPage`                                          |
| `currentPage`     | The page on screen                                                | a successful `loadPage`                                          |
| `lastPage`        | The last page, for the footer                                     | a successful `loadPage`                                          |
| `sortedBy`        | Always `name` (the only sortable column)                          | `handleSort`                                                     |
| `sortDirection`   | `asc` or `desc`                                                   | `handleSort` (put back on failure)                               |
| `searchText`      | The text in the search box, as typed                              | `handleSearchChange`                                             |
| `searchAllBreeds` | "Search all breeds" is ticked: the box searches Apex instead      | `handleSearchScopeChange` (put back on failure)                  |
| `searchTerm`      | The applied search of all breeds, trimmed; empty means none       | `applySearch` (put back on failure)                              |
| `selectedIds`     | `externalId` of the ticked rows                                   | `handleRowSelection`; emptied by each load, pruned by the filter |
| `isLoading`       | A request is running: spinner on, buttons off                     | `loadPage`, `runAction`                                          |
| `errorMessage`    | The text of the error banner; empty when there is no error        | `loadPage`                                                       |
| `requestCounter`  | Number of the latest request; older answers are ignored           | `loadPage`                                                       |

Everything else on screen is computed from these fields by getters: `hasRows`, `hasNoRows`, `isSearching`,
`isFilteringPage`, `searchPlaceholder`, `totalText`, `emptyText`, `showSearch`, `selectedRows`, `rowsToCreate`,
`rowsToDelete`, the button labels and the disabled flags. `visibleRows` is the one derived value kept in a field, so
the table receives the same list on every render instead of a new copy; `updateVisibleRows` is the only place that
sets it, and it runs whenever the rows, the search text or the kind of search change. It also unticks a row the filter
hides, so the bulk buttons never act on a row the user cannot see.

The position (`currentPage`, `lastPage`) is updated only after a successful answer. If a request fails, the footer
still describes the rows that are on screen.

### 3.4 What the page shows

```mermaid
stateDiagram-v2
  [*] --> Loading: tab opened
  Loading --> Rows: answer with breeds
  Loading --> Empty: answer without breeds
  Loading --> Failed: request failed
  Rows --> Loading: page, sort, search of all breeds, or reload after an action
  Rows --> Filtered: text typed in the box (page filter)
  Filtered --> Rows: box emptied
  Filtered --> Loading: page, sort, or reload after an action
  Empty --> Loading: search changed or cleared
  Failed --> Loading: Try again, or any other request
```

| State    | Table                           | Search box                                | Footer                  | Message                                                        |
| -------- | ------------------------------- | ----------------------------------------- | ----------------------- | -------------------------------------------------------------- |
| Loading  | Covered by the spinner          | Covered by the spinner                    | Disabled                | none                                                           |
| Rows     | The page                        | Shown                                     | Shown                   | none                                                           |
| Filtered | The rows of the page that match | Shown                                     | Shown                   | "No breed on this page matches your search..." when none match |
| Empty    | No rows                         | Shown only during a search                | Hidden                  | "No breeds to show." or "No breed matches your search..."      |
| Failed   | The rows of before, if any      | Shown if there are rows or a search is on | Shown if there are rows | Error banner with Try again, and an error toast                |

### 3.5 The table columns

| Column                     | Field                 | Type               | Notes                                                  |
| -------------------------- | --------------------- | ------------------ | ------------------------------------------------------ |
| (checkbox)                 | `externalId`          | selection          | Ticks feed the bulk buttons                            |
| Breed Name                 | `name`                | text               | The only sortable column                               |
| Description                | `description`         | `breedDescription` | Custom type: three lines, no word hyphenation          |
| Average Lifespan (years)   | `averageLifespan`     | number, 0 decimals |                                                        |
| Male Average Weight (kg)   | `maleAverageWeight`   | number, 1 decimal  |                                                        |
| Female Average Weight (kg) | `femaleAverageWeight` | number, 1 decimal  |                                                        |
| Hypoallergenic             | `hypoallergenic`      | boolean            |                                                        |
| Origin                     | `originCountry`       | text               |                                                        |
| In org                     | `inOrg`               | boolean            | Computed in the browser from `recordId`                |
| (row menu)                 |                       | action             | Entries depend on `inOrg` (see [6.6](#66-row-actions)) |

---

## 4. The Apex classes

### 4.1 Class diagram

```mermaid
classDiagram
  direction TB

  class DogBreedController {
    <<entry point, AuraEnabled>>
    +getBreedPage(pageNumber, sortDirection, searchTerm)$ BreedPage
    +createBreeds(breeds)$ ActionResult
    +deleteBreeds(recordIds)$ ActionResult
  }

  class DogBreedPageLoader {
    +String ASCENDING$
    +String DESCENDING$
    +load(pageNumber, sortDirection, searchTerm)$ BreedPage
    -toValidPage(pageNumber)$ Integer
    -requireKnownDirection(sortDirection)$ void
    -loadSearchPage(pageNumber, sortDirection, searchTerm)$ BreedPage
    -matchesAllWords(breed, words)$ Boolean
    -loadDescendingPage(pageNumber)$ BreedPage
    -divide(dividend, divisor, mode)$ Integer
  }

  class DogApiClient {
    +Integer PAGE_SIZE$
    +getPage(apiPage)$ BreedPage
    +getAllBreeds()$ List
    -getPage(apiPage, pageSize)$ BreedPage
    -fetchPageBody(pageNumber, pageSize)$ String
    -midpoint(low, high, decimalDigits)$ Decimal
    -parse(body)$ BreedPage
  }

  class DogBreedRepository {
    +findExisting(externalIds)$ Map
    +markExistingBreeds(page)$ void
    +createBreeds(breeds)$ ActionResult
    +deleteBreeds(recordIds)$ ActionResult
    -toRecord(row)$ Dog_Breed__c
    -describeFailure(breedName, reason)$ String
  }

  class DogBreedErrors {
    +build(message)$ AuraHandledException
  }

  DogBreedController ..> DogBreedPageLoader : load
  DogBreedController ..> DogBreedRepository : markExistingBreeds, createBreeds, deleteBreeds
  DogBreedPageLoader ..> DogApiClient : getPage, getAllBreeds, PAGE_SIZE
  DogBreedPageLoader ..> DogBreedErrors : build
  DogApiClient ..> DogBreedErrors : build
  DogBreedRepository ..> DogBreedErrors : build
```

How to read it: `+` is public, `-` is private, underlined members are static, and a dotted arrow means "uses", with
the members used written on it.

All the classes are `with sharing` and all their methods are `static`: they keep no state between calls, and each
browser request is one Apex transaction.

### 4.2 Who calls whom

Calls only go downward: browser → controller → loader → API client, and controller → repository. No class calls a
class above it.

| Caller                                  | Calls                                                                   | When                                       |
| --------------------------------------- | ----------------------------------------------------------------------- | ------------------------------------------ |
| `dogBreedExplorer` (browser)            | `DogBreedController.getBreedPage`                                       | Every load of a page                       |
|                                         | `DogBreedController.createBreeds`                                       | Create record, Create selected             |
|                                         | `DogBreedController.deleteBreeds`                                       | Delete record, Delete selected             |
| `DogBreedController.getBreedPage`       | `DogBreedPageLoader.load`, then `DogBreedRepository.markExistingBreeds` | Always, in this order                      |
| `DogBreedController.createBreeds`       | `DogBreedRepository.createBreeds`                                       | Always                                     |
| `DogBreedController.deleteBreeds`       | `DogBreedRepository.deleteBreeds`                                       | Always                                     |
| `DogBreedPageLoader.load`               | `DogApiClient.getPage`                                                  | A to Z (once), Z to A (one to three times) |
|                                         | `DogApiClient.getAllBreeds`                                             | A search                                   |
| `DogApiClient`                          | the Dog API through `callout:Dog_API`                                   | Every page it reads                        |
| `DogBreedRepository.markExistingBreeds` | `DogBreedRepository.findExisting`                                       | Every page load                            |
| `DogBreedRepository`                    | SOQL, `Database.insert`, `Database.delete`, all in user mode            | Reads and changes                          |
| loader, API client, repository          | `DogBreedErrors.build`                                                  | Any failure the user must hear about       |

Inside `getBreedPage` the callouts run first and the query second. A callout may follow a query; what Salesforce
forbids is a callout after an uncommitted change to the database, and loading a page changes nothing. Creating and
deleting make no callouts, so the two kinds of work never meet in one transaction.

### 4.3 One responsibility per class

| Class                | Responsible for                                                           | Does not know about                    |
| -------------------- | ------------------------------------------------------------------------- | -------------------------------------- |
| `DogBreedController` | Being the single entry point for the browser; defining the data classes   | How pages are built or records changed |
| `DogBreedPageLoader` | Which breeds belong on the requested page: order, search, paging numbers  | HTTP, JSON, records                    |
| `DogApiClient`       | The HTTP request, its errors, and turning the JSON into `BreedRow`s       | Sorting, searching, records            |
| `DogBreedRepository` | Everything that reads or writes `Dog_Breed__c`, in the user's permissions | The Dog API                            |
| `DogBreedErrors`     | Building an exception whose message reaches the browser                   | Where the error came from              |

The data classes `BreedRow`, `BreedPage` and `ActionResult` are inner classes of `DogBreedController`, because they are
the contract between the browser and Apex. The other classes refer to them by name (for example
`DogBreedController.BreedRow`); this is a reference to a type, not a call.

---

## 5. The data and how it changes shape

### 5.1 The data classes

```mermaid
classDiagram
  direction LR

  class BreedPage {
    +List~BreedRow~ breeds
    +Integer currentPage
    +Integer nextPage
    +Integer lastPage
    +Integer totalRecords
  }

  class BreedRow {
    +String externalId
    +String name
    +String description
    +Decimal averageLifespan
    +Decimal maleAverageWeight
    +Decimal femaleAverageWeight
    +Boolean hypoallergenic
    +String originCountry
    +Id recordId
  }

  class ActionResult {
    +Integer successCount
    +Integer failureCount
    +List~String~ errors
  }

  BreedPage "1" *-- "0..*" BreedRow : breeds
```

| Class          | Direction                         | Why it looks the way it does                                                                                                                                                                |
| -------------- | --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `BreedPage`    | Apex → browser                    | One page plus the numbers the footer needs. `nextPage` is null on the last page.                                                                                                            |
| `BreedRow`     | Apex → browser and browser → Apex | It travels back to Apex when the user creates records. Salesforce fills a class it receives only when each property has `@AuraEnabled` **and** `{ get; set; }`, so every property has both. |
| `ActionResult` | Apex → browser                    | The outcome of a create or delete: counts and one reason per failed row.                                                                                                                    |

`recordId` is empty for a breed that is not in the org and holds the record id for one that is. The browser derives
the "In org" column from it.

### 5.2 From the API to a record

```mermaid
flowchart TB
  json["Dog API JSON<br/>data[].id and data[].attributes"]
  row["BreedRow in Apex<br/>recordId empty"]
  sent["BreedRow sent to the browser<br/>recordId filled when the breed exists"]
  trow["Table row in the browser<br/>BreedRow fields + inOrg"]
  payload["Payload of createBreeds<br/>the 8 breed fields only"]
  row2["BreedRow received by Apex"]
  rec[("Dog_Breed__c record")]

  json -- "DogApiClient.parse:<br/>midpoints, missing parts become null,<br/>missing hypoallergenic becomes false" --> row
  row -- "DogBreedRepository.markExistingBreeds:<br/>one query by External_Id__c" --> sent
  sent -- "loadPage:<br/>inOrg = Boolean(recordId)" --> trow
  trow -- "toBreedPayload:<br/>drops inOrg and recordId" --> payload
  payload -- "Salesforce fills the class<br/>(needs get and set)" --> row2
  row2 -- "DogBreedRepository.toRecord:<br/>long text shortened to fit" --> rec
```

| API JSON                                | `BreedRow`               | Rule                                            | `Dog_Breed__c`             |
| --------------------------------------- | ------------------------ | ----------------------------------------------- | -------------------------- |
| `data[].id`                             | `externalId`             | as is                                           | `External_Id__c`           |
| `attributes.name`                       | `name`                   | as is; required to create; cut to 80 characters | `Name`                     |
| `attributes.description`                | `description`            | as is; cut to 5,000 characters                  | `Description__c`           |
| `attributes.life.min` / `.max`          | `averageLifespan`        | (min + max) / 2, rounded half up, 0 decimals    | `Average_Lifespan__c`      |
| `attributes.male_weight.min` / `.max`   | `maleAverageWeight`      | (min + max) / 2, rounded half up, 1 decimal     | `Male_Average_Weight__c`   |
| `attributes.female_weight.min` / `.max` | `femaleAverageWeight`    | (min + max) / 2, rounded half up, 1 decimal     | `Female_Average_Weight__c` |
| `attributes.hypoallergenic`             | `hypoallergenic`         | missing counts as false                         | `Hypoallergenic__c`        |
| `attributes.origin.country`             | `originCountry`          | as is; cut to 80 characters                     | `Origin__c`                |
| `meta.pagination.current`               | `BreedPage.currentPage`  |                                                 |                            |
| `meta.pagination.next`                  | `BreedPage.nextPage`     | missing on the last page                        |                            |
| `meta.pagination.last`                  | `BreedPage.lastPage`     | missing on the last page, so `current` is used  |                            |
| `meta.pagination.records`               | `BreedPage.totalRecords` |                                                 |                            |

A midpoint is empty when the API gives no range or only one end of it. Text that is too long for its field is cut
with "..." at the end, so a long text never makes a row fail.

---

## 6. Run-time flows

Each flow below starts with a user action and ends with what the user sees.

### 6.1 Opening the page

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant E as dogBreedExplorer
  participant C as DogBreedController
  participant L as DogBreedPageLoader
  participant A as DogApiClient
  participant API as Dog API
  participant R as DogBreedRepository
  participant DB as Dog_Breed__c

  U->>E: opens the Breed Explorer tab
  E->>E: connectedCallback calls loadPage(1), spinner on
  E->>C: getBreedPage(1, "asc", "")
  C->>L: load(1, "asc", "")
  L->>A: getPage(1)
  A->>API: GET breeds?page[number]=1&page[size]=10
  API-->>A: 10 breeds and the paging block
  A-->>L: BreedPage
  L-->>C: BreedPage
  C->>R: markExistingBreeds(page)
  R->>DB: SELECT Id, External_Id__c WHERE External_Id__c IN the 10 ids, WITH USER_MODE
  DB-->>R: the breeds that exist
  R-->>C: recordId filled on those rows
  C-->>E: BreedPage
  E->>E: rows with inOrg, totals, page numbers, spinner off
  E-->>U: table, "283 breeds available from the Dog API", footer "Page 1 of 29"
```

The page always opens on page 1, from A to Z, without a search, because the state starts empty every time the
component is created.

### 6.2 How Apex decides what to load

Every load goes through `DogBreedPageLoader.load`. It checks the input first, so no callout is wasted on a request
it cannot answer.

```mermaid
flowchart TD
  start(["load(pageNumber, sortDirection, searchTerm)"])
  start --> page["toValidPage:<br/>null, 0 or negative becomes 1"]
  page --> dir{"sortDirection is<br/>blank, asc or desc?"}
  dir -- "no" --> bad["error: The sort direction<br/>must be asc or desc"]
  dir -- "yes" --> hasSearch{"searchTerm<br/>blank?"}
  hasSearch -- "no" --> search["loadSearchPage<br/>reads the whole list, any direction"]
  hasSearch -- "yes" --> asc{"sortDirection<br/>blank or asc?"}
  asc -- "yes" --> apiPage["DogApiClient.getPage(page)<br/>the API page itself"]
  asc -- "no, desc" --> desc["loadDescendingPage<br/>cut from the end of the list"]
```

Cost of each kind of request, in callouts, for the current 283 breeds:

| Request                         | Callouts  | Why                                                                          |
| ------------------------------- | --------- | ---------------------------------------------------------------------------- |
| A to Z, any page                | 1         | The API's own page                                                           |
| Z to A, pages 1 to 27           | 3         | Page 1 for the total, then the two API pages that hold the ten wanted breeds |
| Z to A, page 28                 | 2         | The wanted breeds sit on API pages 1 and 2, and page 1 is already in hand    |
| Z to A, page 29                 | 1         | The wanted breeds sit on API page 1 only                                     |
| Search, any page, any direction | 3 or more | The whole list, in pages of 100, following `next`; at most 50 callouts       |

The search reads 3 pages if the API honours the page size of 100. If the API sends smaller pages, the loop simply
follows `next` for longer, up to the limit of 50 callouts, after which it stops with a readable message.

### 6.3 Sorting from Z to A inside Apex

The API only sends A to Z. Position 0 is the first breed from A to Z and position 282 the last. The Z to A page _p_
holds positions `283 − 10p` up to `292 − 10p`, read backwards; positions below 0 do not exist, so page 29 holds only
positions 0 to 2.

```
A to Z list, as the API pages it (10 per page)

API page     1        2      ...      27          28          29
positions   0-9     10-19    ...    260-269    270-279     280-282

Z to A page 1 = positions 282 down to 273
  1. getPage(1)  -> total = 283
  2. getPage(28) -> positions 270-279
  3. getPage(29) -> positions 280-282
  joined list = positions 270..282 (13 rows), wanted rows start at offset 3
  read from index 12 down to index 3 -> positions 282, 281, ..., 273
```

```mermaid
sequenceDiagram
  autonumber
  participant L as DogBreedPageLoader
  participant A as DogApiClient
  participant API as Dog API

  L->>A: getPage(1)
  A->>API: page 1
  API-->>A: 10 breeds, records = 283
  A-->>L: total = 283
  Note over L: page 1 from Z to A covers positions 273 to 282,<br/>which sit on API pages 28 and 29
  L->>A: getPage(28)
  A->>API: page 28
  API-->>L: positions 270 to 279
  L->>A: getPage(29)
  A->>API: page 29
  API-->>L: positions 280 to 282
  Note over L: join the two pages, keep 273 to 282,<br/>walk them backwards
  L-->>L: BreedPage with 282, 281, ..., 273
```

The loader never reads past the rows it really received, so a list that shrank between two callouts gives a shorter
page instead of an error. A page beyond the start of the list comes back empty.

"A to Z" is the API's own order, which ignores spaces: "Bullmastiff" comes before "Bull Terrier", and "Greater Swiss
Mountain Dog" before "Great Pyrenees". Z to A is the exact reverse of that order.

### 6.4 Searching

The search box looks only at the breed name, and it works in one of two ways, chosen with the **Search all breeds**
checkbox next to it.

| Checkbox      | Where it looks                                    | When it runs                | Cost                         |
| ------------- | ------------------------------------------------- | --------------------------- | ---------------------------- |
| Off (default) | The rows of the page on screen, as the brief asks | On every key                | None: it runs in the browser |
| On            | Every breed of the Dog API                        | When the user presses Enter | 3 or more callouts (see 6.2) |

**Filtering the page (checkbox off).** `handleSearchChange` keeps the typed text in `searchText`, and
`updateVisibleRows` keeps the rows whose name matches it. Apex is never called. The filter stays on when the user goes
to another page, sorts, or after a row action: every load runs `updateVisibleRows` on the new rows. The line above the
table says, for example, `2 of 10 breeds on this page match "terrier"`, and the footer stays, so the user can look
for the breed on the next page.

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant E as dogBreedExplorer
  participant T as dogBreedTable

  U->>E: types "terr" (change)
  E->>E: searchText = "terr", updateVisibleRows
  E->>E: keep the rows whose name matches, untick the rows that are hidden
  E->>T: data = the matching rows of the page
  T-->>U: the rows that match, at once
```

**Searching all the breeds (checkbox on).** The search starts when the user presses Enter, not on every key, because
each search reads the whole list. Ticking the checkbox with text already in the box starts it at once.

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant E as dogBreedExplorer
  participant C as DogBreedController
  participant L as DogBreedPageLoader
  participant A as DogApiClient
  participant API as Dog API
  participant R as DogBreedRepository

  U->>E: types "gold retr" and presses Enter (commit)
  E->>E: applySearch: trims the text, stops if it is the search already applied
  E->>E: remembers the old search, applies the new one
  E->>C: getBreedPage(1, sortDirection, "gold retr")
  C->>L: load(1, sortDirection, "gold retr")
  L->>A: getAllBreeds()
  loop until the API names no next page (at most 50 callouts)
    A->>API: GET breeds?page[number]=n&page[size]=100
    API-->>A: up to 100 breeds and the paging block
  end
  A-->>L: every breed, A to Z
  L->>L: keep breeds whose name holds every word
  L->>L: paging numbers for the matches, cut the page (backwards for desc)
  L-->>C: BreedPage of matches
  C->>R: markExistingBreeds(page)
  R-->>C: recordId filled where the breed exists
  C-->>E: BreedPage
  E-->>U: the matches, the number of matches, a footer for the matches
```

How a name matches, in both ways of searching. The rule is written once in each layer, `matchesSearch` in
`dogBreedUtils` and `matchesAllWords` in `DogBreedPageLoader`, and both are tested for the same rules (capitals,
spaces around the text, every word needed, a breed without a name), so the page filter and the search of all breeds
agree:

```mermaid
flowchart LR
  term["Search text<br/>'  GOLD retr '"] --> words["trim, lower case,<br/>split on spaces<br/>['gold', 'retr']"]
  name["Breed name<br/>'Golden Retriever'"] --> lower["lower case<br/>'golden retriever'"]
  words --> test{"every word found<br/>inside the name?"}
  lower --> test
  test -- "yes" --> keep["kept"]
  test -- "no" --> drop["left out"]
```

- Capitals do not matter, the order of the words does not matter, and a word can be part of a longer word.
- Only the name is searched; the description and the origin are not.
- A breed without a name never matches.

What each action in the search area does:

| User action                        | Event fired        | Checkbox off (page filter)                                           | Checkbox on (all breeds)                                                                                                 |
| ---------------------------------- | ------------------ | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| Types text                         | `change`           | The table shows the matching rows                                    | Nothing yet; the search waits for Enter                                                                                  |
| Presses Enter                      | `commit`           | Nothing more; the filter already runs                                | Searches all breeds, from page 1 of the matches                                                                          |
| Clicks the clear button of the box | `commit`, `change` | Every row of the page is shown again                                 | One reload of page 1 without a search; if both events arrive, the second finds the search already empty and does nothing |
| Deletes all the text               | `change`           | Same as clearing                                                     | Same as clearing                                                                                                         |
| Ticks the checkbox                 | `change`           | n/a                                                                  | Searches all breeds for the text already in the box, if any                                                              |
| Unticks the checkbox               | `change`           | Reloads page 1 without a search, if one was applied, then filters it | n/a                                                                                                                      |

If a search of all breeds fails, the previous search is put back in the state, because the rows on screen still belong
to it; if the request came from the checkbox, the checkbox goes back too. The typed text stays in the box, so pressing
Enter again retries.

While a search of all breeds is on, paging and sorting work on the matches: every later `getBreedPage` call sends the
same `searchTerm`. The page filter is never sent to Apex.

### 6.5 Sorting and paging

**Sorting.** Breed Name is the only sortable column. A click on its header makes the table fire `sort`.

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant T as dogBreedTable
  participant E as dogBreedExplorer
  participant C as DogBreedController

  U->>T: clicks the Breed Name header
  T->>E: sort (fieldName "name", sortDirection "desc")
  E->>E: remember the old column and direction, show the new arrow
  E->>C: getBreedPage(1, "desc", searchTerm)
  alt answer arrives
    C-->>E: page 1 from Z to A
    E-->>U: rows in the new order
  else request fails
    C-->>E: error
    E->>E: put the old arrow back, show the banner and a toast
  end
```

Sorting always starts again from page 1, and it sorts the whole list (or all the matches of a search), not only the
rows on screen.

**Paging.** The footer works only with numbers. It never calls Apex.

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant F as dogBreedPagination
  participant E as dogBreedExplorer
  participant C as DogBreedController

  alt Previous or Next
    U->>F: clicks Next
    F->>E: gotopage (currentPage + 1)
  else page field
    U->>F: types 21 and presses Enter
    F->>F: whole number from 1 to lastPage, and not the current page?
    F->>E: gotopage (21)
  end
  E->>C: getBreedPage(page, sortDirection, searchTerm)
  C-->>E: BreedPage
  E->>F: current-page and last-page change
  F-->>U: new position, buttons enabled or disabled
```

| Footer rule                                  | How                                                                                                                                 |
| -------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| Previous is disabled on the first page       | `currentPage <= 1`, or a request is running                                                                                         |
| Next is disabled on the last page            | `currentPage >= lastPage`, or a request is running                                                                                  |
| Typing does not load anything                | Only Enter sends `gotopage`; "21" never loads page 2 on the way                                                                     |
| A wrong number is refused                    | "Enter a whole number from 1 to N." appears under the footer, and the wrong number stays in the field so the user can fix it        |
| Leaving the field drops what was typed       | On blur the field shows the current page again                                                                                      |
| After a failed load the field is right again | `renderedCallback` puts the current page back when the page changes or a request ends; any other render leaves the typed text alone |

### 6.6 Row actions

The row menu is built for each row by `getRowActions`:

```mermaid
flowchart LR
  row["Row"] --> q{"inOrg?"}
  q -- "yes" --> m1["Navigate to record<br/>Delete record"]
  q -- "no" --> m2["Create record"]
```

All actions that change data go through one method, `runAction`, so they behave the same way:

```mermaid
flowchart TD
  a(["runAction(action)"]) --> busy{"a request<br/>already running?"}
  busy -- "yes" --> ignore(["ignored"])
  busy -- "no" --> on["spinner on"]
  on --> run["await action()"]
  run -- "returned false:<br/>the user cancelled" --> off["spinner off"] --> stop(["no reload"])
  run -- "threw:<br/>the call itself failed" --> toast["error toast: The action could not be completed"] --> reload
  run -- "finished" --> reload["loadPage(currentPage)"]
  reload --> done(["table, In org column and menus up to date, spinner off"])
```

The reload also runs after a failed action, because the table may no longer match the org (for example, a record was
deleted by someone else in the meantime).

**Create record**

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant E as dogBreedExplorer
  participant C as DogBreedController
  participant R as DogBreedRepository
  participant DB as Dog_Breed__c

  U->>E: Create record on "Beagle"
  E->>E: runAction, spinner on
  E->>C: createBreeds([payload of the row])
  C->>R: createBreeds(rows)
  R->>R: rows without a name are reported, the others become records
  R->>DB: Database.insert(records, allOrNone false, USER_MODE)
  DB-->>R: one SaveResult per record
  R-->>C: ActionResult (counts and reasons)
  C-->>E: ActionResult
  E-->>U: toast "1 breed created"
  E->>C: getBreedPage(currentPage, sortDirection, searchTerm)
  C-->>E: same page, Beagle now has a recordId
  E-->>U: In org ticked, menu offers Navigate and Delete
```

**Delete record**

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant E as dogBreedExplorer
  participant LC as LightningConfirm
  participant C as DogBreedController
  participant R as DogBreedRepository
  participant DB as Dog_Breed__c

  U->>E: Delete record on "Akita"
  E->>E: runAction, spinner on
  E->>LC: open "Delete Akita from the org?"
  alt user cancels
    LC-->>E: false
    E->>E: spinner off, nothing reloaded
  else user confirms
    LC-->>E: true
    E->>C: deleteBreeds([recordId])
    C->>R: deleteBreeds(ids)
    R->>DB: SELECT Id, Name WHERE Id IN ids, WITH USER_MODE
    DB-->>R: only Dog Breed records the user can see
    R->>DB: Database.delete(records, allOrNone false, USER_MODE)
    DB-->>R: one DeleteResult per record
    R-->>C: ActionResult
    C-->>E: ActionResult
    E-->>U: toast "1 breed deleted"
    E->>C: getBreedPage(currentPage, sortDirection, searchTerm)
    E-->>U: In org cleared, menu offers Create
  end
```

The query before the delete is what limits the method to Dog Breed records: an id of another object, or of a record
that no longer exists, matches nothing and is not deleted.

**Navigate to record** needs no Apex. The explorer calls `NavigationMixin.Navigate` with a `standard__recordPage`
reference (`Dog_Breed__c`, the row's `recordId`, `view`), and Lightning opens the record page.

### 6.7 Creating or deleting several breeds at once

```mermaid
flowchart LR
  tick["User ticks rows"] --> sel["rowselection:<br/>selectedIds = their externalIds"]
  sel --> split{"inOrg?"}
  split -- "no" --> c["rowsToCreate<br/>Create selected (n)"]
  split -- "yes" --> d["rowsToDelete<br/>Delete selected (n)"]
  c --> rc["runAction(createRows)"]
  d --> rd["runAction(deleteRows)<br/>with one confirmation"]
  rc --> reload["reload the page,<br/>selection emptied"]
  rd --> reload
```

- A selection may mix both kinds of rows. Each button acts only on its own part and shows how many breeds that is.
- A button is disabled when its count is 0 or a request is running.
- The selection only covers the rows on screen. Every load empties it, and a row the page filter hides is unticked,
  so it never refers to rows that are gone or hidden.
- Apex handles the whole selection in one insert or one delete, with partial success: one bad row does not stop the
  others. The tests run a batch of 200 rows.

How the outcome is reported (`reportResult`):

| Outcome               | Toast   | Title                        | Message                                                                                         |
| --------------------- | ------- | ---------------------------- | ----------------------------------------------------------------------------------------------- |
| Every row worked      | success | "3 breeds created"           | One breed: "Beagle was saved in the org." Several: "Every selected breed was saved in the org." |
| Some worked, some not | warning | "2 breeds created, 1 failed" | Up to three reasons, then "And N more." when there are more                                     |
| None worked           | error   | "Could not create 3 breeds"  | The reasons; if there are none, "Nothing was changed. The table will reload."                   |

Deleting uses the same texts with "deleted" and "removed from the org". The last case without reasons happens when the
records to delete no longer exist.

### 6.8 Answers that arrive too late

Every load takes a number. An answer is used only if no newer request started after it, so a slow answer can never
replace a newer page. While a request runs, the spinner covers the table and the buttons are disabled, so this is
rare; the counter makes sure it is also harmless.

```mermaid
sequenceDiagram
  participant E as dogBreedExplorer
  participant C as Apex

  E->>C: request 1 (counter = 1)
  E->>C: request 2 (counter = 2)
  C-->>E: answer 2
  Note over E: 2 is the latest, so it is shown and the spinner goes off
  C-->>E: answer 1, late
  Note over E: 1 is not the latest, so it is ignored, error or not
```

---

## 7. Error handling

### 7.1 The path of an error

```mermaid
flowchart LR
  subgraph apex["Apex"]
    cause["Cause:<br/>network failure or timeout,<br/>status other than 200,<br/>unreadable JSON,<br/>no read permission,<br/>invalid input"]
    log["System.debug at ERROR level<br/>(technical detail, for support)"]
    build["DogBreedErrors.build(message)<br/>AuraHandledException<br/>with a readable message"]
    cause -. "some causes,<br/>see the table below" .-> log
    cause --> build
  end

  subgraph lwc["Browser"]
    read["getErrorMessage(error)<br/>error.body.message"]
    banner["Error banner<br/>with Try again"]
    toast["Error toast"]
    read --> banner
    read --> toast
  end

  build -- "thrown to the browser" --> read
```

`DogBreedErrors.build` both creates the `AuraHandledException` with the message and calls `setMessage`, so the
message is the same in the browser and inside Apex (which the tests rely on). The user never sees a stack trace.

A failed **row** is not an exception: it is counted in `ActionResult` and its reason is added to `errors`, so the other
rows still go through.

### 7.2 Every message the user can see

| Where                                | Situation                                | Message                                                                              | Detail logged |
| ------------------------------------ | ---------------------------------------- | ------------------------------------------------------------------------------------ | ------------- |
| `DogApiClient`                       | Network failure or no answer within 20 s | Could not reach the Dog API. Please try again.                                       | Yes           |
| `DogApiClient`                       | Status other than 200                    | The Dog API answered with status N. Please try again later.                          | No            |
| `DogApiClient`                       | JSON that cannot be read                 | The Dog API sent a response we could not read.                                       | Yes           |
| `DogApiClient.getAllBreeds`          | More than 50 callouts needed             | The Dog API list is too long to search. Please browse the pages instead.             | No            |
| `DogBreedPageLoader`                 | Unknown sort direction                   | The sort direction must be "asc" or "desc".                                          | No            |
| `DogBreedPageLoader`                 | Z to A, but the API gave no total        | The Dog API did not say how many breeds it has, so the list cannot be sorted Z to A. | No            |
| `DogBreedRepository.findExisting`    | The user may not read Dog Breeds         | You do not have permission to read Dog Breed records.                                | Yes           |
| `DogBreedRepository.deleteBreeds`    | The query before the delete is refused   | You do not have permission to delete Dog Breed records.                              | Yes           |
| `DogBreedRepository.createBreeds`    | Row without a name                       | A breed without a name: the name is required                                         | (row)         |
| `DogBreedRepository.createBreeds`    | The breed already exists (duplicate id)  | _Breed name_: already exists in the org                                              | (row)         |
| `DogBreedRepository` create / delete | Any other refusal, including permissions | _Breed name_: _Salesforce's reason_                                                  | (row)         |
| `dogBreedExplorer.loadPage`          | Any load failure                         | Banner with the message above, and the toast "Could not load the dog breeds"         | n/a           |
| `dogBreedExplorer.runAction`         | The Apex call of an action fails         | Toast "The action could not be completed" with the message                           | n/a           |
| `dogBreedPagination`                 | Page number not valid                    | Enter a whole number from 1 to N.                                                    | n/a           |

---

## 8. Security

Every request passes several independent checks. Each one is enforced by Salesforce, not by the page, so it holds
even if someone calls the Apex methods without the page.

```mermaid
flowchart LR
  user(["User"]) --> c1{"Apex class access<br/>DogBreedController"}
  c1 -- "granted" --> ctrl["DogBreedController"]
  c1 -- "missing" --> x1["call refused by Salesforce"]

  ctrl --> c2{"External credential<br/>principal access"}
  c2 -- "granted" --> api["Dog API"]
  c2 -- "missing" --> x2["callout refused"]

  ctrl --> c3{"User mode:<br/>object, field and<br/>sharing permissions"}
  c3 -- "granted" --> db[("Dog_Breed__c")]
  c3 -- "missing" --> x3["query refused or<br/>row reported as failed"]
```

| Measure                       | Where                                                                  | Effect                                                                                   |
| ----------------------------- | ---------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| One permission set            | `Dog_Breed_Manager`                                                    | App, tabs, Apex class, Dog API principal, object and field access in one place           |
| `with sharing`                | Every Apex class                                                       | The user's record sharing applies                                                        |
| User mode                     | Every query (`WITH USER_MODE`) and every DML (`AccessLevel.USER_MODE`) | Object, field and sharing permissions of the user apply; nothing runs as system          |
| Delete limited to Dog Breeds  | `DogBreedRepository.deleteBreeds`                                      | Ids are first matched against `Dog_Breed__c`; other ids are ignored                      |
| Input checked                 | `DogBreedPageLoader`, `DogBreedRepository`                             | Direction must be known, page number is corrected, name is required, text is cut to size |
| Payload limited               | `toBreedPayload` in the explorer                                       | Only the eight breed fields are sent to Apex                                             |
| No secret in the code         | Named and External Credential                                          | The API is public; the address lives in Setup metadata                                   |
| Readable, safe error messages | `DogBreedErrors`                                                       | The browser gets a short message; the technical detail stays in the debug log            |

---

## 9. Tests

### 9.1 What is tested and how

```mermaid
flowchart LR
  subgraph apexTests["Apex tests (59)"]
    t1["DogApiClientTest (16)"]
    t2["DogBreedPageLoaderTest (17)"]
    t3["DogBreedRepositoryTest (18)"]
    t4["DogBreedControllerTest (7)"]
    t5["DogBreedErrorsTest (1)"]
    sup["DogBreedTestSupport<br/>DogApiMock, PagedDogApiMock,<br/>test users, fixtures"]
    fix[("Static resources<br/>DogApiFirstPage<br/>DogApiLastPage")]
    sup --> fix
  end

  subgraph jestTests["Jest tests (59)"]
    j1["dogBreedExplorer (34)"]
    j2["dogBreedPagination (18)"]
    j3["dogBreedUtils (7)"]
    mocks["Apex methods, LightningConfirm<br/>and navigation mocked"]
  end

  t1 --> sup
  t2 --> sup
  t3 --> sup
  t4 --> sup
  j1 --> mocks
```

| Helper            | What it stands in for                                                                                                                               |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `DogApiMock`      | The Dog API answering with a given status and body, or failing like a network error; it keeps the last request                                      |
| `PagedDogApiMock` | A Dog API with N generated breeds that pages like the real one, honours the page size and records every page asked for, so tests can count callouts |
| Static resources  | Two saved API answers: a real first page and a made-up last page without `next` and `last`                                                          |
| Test users        | A manager (with the permission set), an outsider (without it) and a read-only user (permission set built in the test)                               |

No test reaches the real Dog API or a real org: Apex tests use `HttpCalloutMock`, and Jest replaces the Apex methods
with mocks.

### 9.2 What the tests prove, per layer

| Layer                | Examples of what is checked                                                                                                         |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `DogApiClient`       | Mapping and rounding, missing values, the last page, every error, the full-list loop and its limit                                  |
| `DogBreedPageLoader` | Z to A at the start, middle and end of the list, the number of callouts, every search rule, invalid input                           |
| `DogBreedRepository` | Create and delete with partial success, duplicates, long text, missing name, permissions, a batch of 200                            |
| `DogBreedController` | The layers work together, including "In org" in every mode and the error without permission                                         |
| `dogBreedExplorer`   | Every flow of [section 6](#6-run-time-flows), including both ways of searching, the late answer and the rollback of sort and search |
| `dogBreedPagination` | Disabled buttons, the page field, its validation, and that a render never wipes what the user is typing                             |
| `dogBreedUtils`      | Error text, toasts, and the search rule                                                                                             |

---

## 10. File map

```
force-app/main/default
├── applications/Dog_Breeds.app-meta.xml          the app
├── classes/
│   ├── DogBreedController.cls                     entry point for the browser, data classes
│   ├── DogBreedPageLoader.cls                     A to Z, Z to A and search pages
│   ├── DogApiClient.cls                           callout and JSON parsing
│   ├── DogBreedRepository.cls                     queries and DML on Dog_Breed__c
│   ├── DogBreedErrors.cls                         readable exceptions
│   ├── DogBreedTestSupport.cls                    mocks, users and fixtures for the tests
│   └── *Test.cls                                  one test class per class above
├── contentassets/dog_breeds_app_icon.*            app logo
├── externalCredentials/Dog_API.*                  no-authentication credential and its principal
├── layouts/Dog_Breed__c-Dog Breed Layout.*        the record page layout
├── namedCredentials/Dog_API.*                     the Dog API address
├── lwc/
│   ├── dogBreedExplorer/                          the page and its page filter (with __tests__)
│   ├── dogBreedTable/                             datatable + breedDescription cell layout
│   ├── dogBreedPagination/                        the footer (with __tests__)
│   └── dogBreedUtils/                             shared helpers (with __tests__)
├── objects/Dog_Breed__c/                          object, 7 custom fields, All list view
├── permissionsets/Dog_Breed_Manager.*             all access in one place
├── staticresources/DogApiFirstPage.*, DogApiLastPage.*   saved API answers for the tests
└── tabs/Breed_Explorer.*, Dog_Breed__c.*          component tab and object tab
```
