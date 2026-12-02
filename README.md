# Dog Breeds

A Salesforce app that lists the dog breeds published by the [Dog API](https://dogapi.dog/) and lets the user create,
open and delete the matching **Dog Breed** records in the org. It is made of an Apex REST callout and a set of Lightning
Web Components, and it was built as a take-home assignment.

## What it does

The **Dog Breeds** app has a **Breed Explorer** tab that shows one page of ten breeds at a time (the Dog API lists 283
breeds at the time of writing).

![The Breed Explorer page: search box, Search all breeds checkbox, total, bulk buttons, the table of breeds with the In org column and row menus, and the footer with Previous, the page number and Next. Dashed outlines mark the component that draws each part.](docs/images/breed-explorer-layout.svg)

| Requirement                                                   | How it works                                                                                                                                                                                                                                                                                                            |
| ------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Custom object for the breeds                                  | `Dog_Breed__c` with Breed Name, Description, Average Lifespan, Male and Female Average Weight, Hypoallergenic and Origin, plus a unique `External_Id__c` that holds the Dog API id. Its page layout and "All" list view show every field                                                                                |
| Table filled from the Dog API                                 | Apex calls the API through a Named Credential; the table shows name, description, lifespan, weights, hypoallergenic and origin                                                                                                                                                                                          |
| Footer in its own component, Previous and Next                | `dogBreedPagination`; Previous is disabled on the first page and Next on the last; the table always opens on page 1. A page number field lets the user jump to any page (an addition to the brief)                                                                                                                      |
| "In org" column                                               | A tick when a record with the same `External_Id__c` exists                                                                                                                                                                                                                                                              |
| Sorting by Breed Name                                         | Click the column header. It sorts **all 283 breeds**, not only the visible page, and the footer keeps the chosen order                                                                                                                                                                                                  |
| Row actions                                                   | A breed in the org offers **Navigate to record** and **Delete record**; a breed not in the org offers **Create record**, using the data of the row                                                                                                                                                                      |
| Refresh, spinner, toasts                                      | The table reloads after every action. A spinner covers loading and actions. Toasts report success, partial success and failure                                                                                                                                                                                          |
| Bonus 1: create or delete several breeds at once, with counts | Tick rows, then use **Create selected (n)** or **Delete selected (n)**. Deleting asks for confirmation. The toast says how many worked and why the others did not                                                                                                                                                       |
| Bonus 2: search                                               | As the brief asks, the search box filters the breeds of the **page on screen** by name as the user types, with no call to the server. Ticking **Search all breeds** makes it search the names of **all** breeds instead (press Enter); sorting and paging then work on the matches. The clear button ends either search |

## How to run it

You need the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) and an org (a Developer Edition org
or a scratch org; `config/project-scratch-def.json` is included).

```bash
# 1. Sign in to the org and give it an alias
sf org login web --alias dogs

# 2. Deploy everything (object, layout, Apex, components, labels, app, tabs, credentials, permission set)
sf project deploy start --source-dir force-app --target-org dogs

# 3. Give your user access (object, Apex, the Dog API connection, the app and its tabs)
sf org assign permset --name Dog_Breed_Manager --target-org dogs

# 4. Open the org, then pick the Dog Breeds app in the App Launcher
sf org open --target-org dogs
```

The Dog API is public, so the connection needs no secret. The external credential `Dog_API` has no authentication and a
named principal; the permission set `Dog_Breed_Manager` grants access to that principal, so step 3 is required for the
page to load any data.

### Run the tests

```bash
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 10 --target-org dogs
```

All the Apex tests pass with 100% coverage on every class. The callouts are never real: `HttpCalloutMock` fakes the Dog
API, and two saved API answers in `force-app/main/default/staticresources` serve as fixtures.

The components have Jest tests (69 tests: the page, the footer, the helpers and the labels; 100% of the component
lines). Apex and the Dog API are mocked, so
they need no org:

```bash
npm install
npm run test:unit
```

### Check the code quality

```bash
sf plugins install code-analyzer
npm install
sf code-analyzer run --workspace force-app --target force-app --rule-selector recommended --view table
```

With the recommended rules (PMD, ESLint, RetireJS and copy-paste detection) the analyzer reports no violations.

Every commit also runs checks of its own, through Husky and lint-staged: Prettier formats the staged files, ESLint
checks the staged component code, and Jest runs the tests related to the staged components. A failure stops the commit
([docs/ARCHITECTURE.md, section 11](docs/ARCHITECTURE.md#11-development-workflow) shows the whole chain).

## How it is built

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains the architecture in depth, with diagrams of every flow from the
click to the database and back. In short:

```mermaid
flowchart LR
  subgraph browser["Browser (Lightning Web Components)"]
    exp["dogBreedExplorer<br/>the page"]
    table["dogBreedTable<br/>the grid"]
    footer["dogBreedPagination<br/>the footer"]
    utils["dogBreedUtils<br/>toasts, error text, search rule"]
    labels["dogBreedLabels<br/>the texts (Custom Labels)"]
    exp --> table
    exp --> footer
    exp -.-> utils
    exp -.-> labels
  end

  subgraph apex["Salesforce server (Apex)"]
    ctrl["DogBreedController<br/>the only entry point"]
    loader["DogBreedPageLoader<br/>A to Z, Z to A, search"]
    client["DogApiClient<br/>callout and parsing"]
    repo["DogBreedRepository<br/>read, create, delete"]
    types["DogBreedTypes<br/>the data exchanged"]
    ctrl --> loader --> client
    ctrl --> repo
  end

  api(["Dog API"])
  db[("Dog_Breed__c<br/>records")]

  exp -- "getBreedPage<br/>createBreeds<br/>deleteBreeds" --> ctrl
  client -- "Named Credential<br/>callout:Dog_API" --> api
  repo -- "user mode" --> db
```

**Components** (`force-app/main/default/lwc`)

- `dogBreedExplorer`: the page. It holds the state (rows, page, sort, search, ticked rows), filters the page on
  screen, calls Apex and shows toasts.
- `dogBreedTable`: extends `lightning-datatable` with a column type that wraps long descriptions cleanly.
- `dogBreedPagination`: the footer. It knows nothing about the API; it shows the page it is given and reports the page
  the user asked for.
- `dogBreedUtils`: helpers shared by the components: error text, toasts and the search rule.
- `dogBreedLabels`: every text the components show, read from Custom Labels, and a helper that fills their
  placeholders ("{0} breeds created").

**Apex** (`force-app/main/default/classes`), each class with logic has a test class

- `DogBreedController`: the only class the components call; a thin entry point.
- `DogBreedTypes`: the data the page and Apex exchange (a table row, a page, the outcome of an action). It holds no
  logic and depends on no other class, so no class depends on the controller.
- `DogApiClient`: the callout and the JSON parsing. Lifespan and weights are stored as the midpoint of the API's ranges.
- `DogBreedPageLoader`: builds the page the table asks for: A to Z, Z to A, or the matches of a search.
- `DogBreedRepository`: reads, creates and deletes `Dog_Breed__c` records, always with the user's own permissions.
- `DogBreedErrors`: turns failures into messages the user can read.

## Design decisions

- **The Dog API cannot sort or search.** It sends its list from A to Z, in pages of the size asked for (the app asks for
  ten). A to Z is simply the API page. Z to A is cut from the end of the list and reversed, which costs at most three
  callouts.
- **Two searches, one rule.** The brief asks for a search of the current set of data, so by default the box filters the
  ten rows on screen in the browser, instantly and with no callout. Because a user often wants a breed that is not on
  the page, ticking **Search all breeds** runs the same search in Apex over the whole list (large pages, following the
  API's own "next" page, never more than 50 callouts or 100 seconds) and pages the matches. Both keep the breeds whose name holds every
  typed word, whatever the capitals; the rule is written once in each layer (`matchesSearch` in the browser,
  `DogBreedPageLoader` in Apex).
- **Matching a breed to a record uses the API id, not the name.** Names can repeat or change; `External_Id__c` is unique.
  This is also what keeps the "In org" column right after a create or a delete.
- **Security is enforced in Apex.** Classes run `with sharing`, queries and DML use user mode, and the permission set is
  the single place that grants access. A user without it gets a readable message, not a crash. It includes Modify All
  on Dog Breed records, because read/write sharing alone would let a manager delete only the breeds they created.
- **Out-of-date answers are ignored.** Every request takes a number; an answer is used only if no newer request started,
  so two quick clicks can never show the older page.
- **Apex classes sent back from the browser need getters and setters** on every field, as well as `@AuraEnabled`. Without
  them the rows arrive empty. The data classes in `DogBreedTypes` explain this.
- **Every text is a Custom Label.** The page's texts (category `DogBreeds`) and the messages Apex sends (category
  `DogBreedsApex`) are 71 labels, so the app can be translated in Setup without touching the code. Texts with values
  have numbered placeholders ("{0} breeds created") and are whole sentences, so a translation can reorder them.
- **Bulk actions report each row.** `Database.insert` and `Database.delete` run with partial success, so one bad row does not
  stop the others, and the result carries the counts and the reasons.
- **Navigate to record shows no spinner and no toast.** Create and delete change data and wait for the server, so they
  show both. Navigating changes nothing and has no outcome to report: the record page opening is the confirmation, and
  Lightning's navigation service does not tell the component whether it succeeded.

## Known limits and next steps

- Each page change inside a search of all breeds repeats the full read of the list. Caching the list (for example in
  Platform Cache) would remove those callouts; it was left out to keep the design simple.
- Both searches match the breed name only. Searching the description or the origin would be a small change in
  `matchesSearch` and `DogBreedPageLoader`.
- "A to Z" is the API's own order, which ignores spaces: "Bullmastiff" comes before "Bull Terrier". Z to A is the exact
  reverse of that order.
- The Jest tests run the components against mocks. They do not replace a look at the real page in the org, for example
  for the table layout on a narrow window.
