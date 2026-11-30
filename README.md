# Dog Breeds

A Salesforce app that lists the dog breeds published by the [Dog API](https://dogapi.dog/) and lets the user create,
open and delete the matching **Dog Breed** records in the org. It is made of an Apex REST callout and a set of Lightning
Web Components, and it was built as a take-home assignment.

## What it does

The **Dog Breeds** app has a **Breed Explorer** tab that shows one page of ten breeds at a time (283 in total).

| Requirement                                                   | How it works                                                                                                                                                                                       |
| ------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Custom object for the breeds                                  | `Dog_Breed__c` with Breed Name, Description, Average Lifespan, Male and Female Average Weight, Hypoallergenic and Origin, plus a unique `External_Id__c` that holds the Dog API id                 |
| Table filled from the Dog API                                 | Apex calls the API through a Named Credential; the table shows name, description, lifespan, weights, hypoallergenic and origin                                                                     |
| Footer in its own component, Previous and Next                | `dogBreedPagination`; Previous is disabled on the first page and Next on the last; the table always opens on page 1. A page number field lets the user jump to any page (an addition to the brief) |
| "In org" column                                               | A tick when a record with the same `External_Id__c` exists                                                                                                                                         |
| Sorting by Breed Name                                         | Click the column header. It sorts **all 283 breeds**, not only the visible page, and the footer keeps the chosen order                                                                             |
| Row actions                                                   | A breed in the org offers **Navigate to record** and **Delete record**; a breed not in the org offers **Create record**, using the data of the row                                                 |
| Refresh, spinner, toasts                                      | The table reloads after every action. A spinner covers loading and actions. Toasts report success, partial success and failure                                                                     |
| Bonus 1: create or delete several breeds at once, with counts | Tick rows, then use **Create selected (n)** or **Delete selected (n)**. Deleting asks for confirmation. The toast says how many worked and why the others did not                                  |
| Bonus 2: search                                               | The search box looks for the typed words in the breed name across **all** breeds. Press Enter to search; the clear button ends the search. Sorting and paging work on the matches                  |

## How to run it

You need the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) and an org (a Developer Edition org
or a scratch org; `config/project-scratch-def.json` is included).

```bash
# 1. Sign in to the org and give it an alias
sf org login web --alias dogs

# 2. Deploy everything (object, Apex, components, app, tab, credentials, permission set)
sf project deploy start --source-dir force-app --target-org dogs

# 3. Give your user access (object, Apex, the Dog API connection, the app and the tab)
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

The components have Jest tests (44 tests: the page, the footer and the helpers). Apex and the Dog API are mocked, so
they need no org:

```bash
npm install
npm run test:unit
```

### Check the code quality

```bash
npm install
sf code-analyzer run --workspace force-app --target force-app --rule-selector recommended --view table
```

The analyzer reports no violations. Prettier and ESLint run on every commit through Husky and lint-staged.

## How it is built

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains the architecture in depth, with diagrams of every flow from the
click to the database and back. In short:

```
Browser                                   Salesforce (Apex)                       Outside
dogBreedExplorer ── getBreedPage ───────▶ DogBreedController ──▶ DogBreedPageLoader ──▶ DogApiClient ──▶ Dog API
  ├─ dogBreedTable (the grid)                    │                                       (Named Credential)
  ├─ dogBreedPagination (the footer)             └──▶ DogBreedRepository (records: read, create, delete)
  └─ dogBreedUtils (toasts, error text)
```

**Components** (`force-app/main/default/lwc`)

- `dogBreedExplorer`: the page. It holds the state (rows, page, sort, search, ticked rows), calls Apex and shows toasts.
- `dogBreedTable`: extends `lightning-datatable` with a column type that wraps long descriptions cleanly.
- `dogBreedPagination`: the footer. It knows nothing about the API; it shows the page it is given and reports the page
  the user asked for.
- `dogBreedUtils`: helpers shared by the components.

**Apex** (`force-app/main/default/classes`), each class with a test class

- `DogBreedController`: the only class the components call. It is a thin entry point that also defines the data classes
  sent to the browser.
- `DogApiClient`: the callout and the JSON parsing. Lifespan and weights are stored as the midpoint of the API's ranges.
- `DogBreedPageLoader`: builds the page the table asks for: A to Z, Z to A, or the matches of a search.
- `DogBreedRepository`: reads, creates and deletes `Dog_Breed__c` records, always with the user's own permissions.
- `DogBreedErrors`: turns failures into messages the user can read.

## Design decisions

- **The Dog API cannot sort or search.** It sends its list from A to Z, ten per page. A to Z is simply the API page. Z to A
  is cut from the end of the list and reversed, which costs at most three callouts. A search reads the whole list
  (large pages, following the API's own "next" page, never more than 50 callouts), keeps the breeds whose name holds all
  the typed words, and pages the result.
- **Matching a breed to a record uses the API id, not the name.** Names can repeat or change; `External_Id__c` is unique.
  This is also what keeps the "In org" column right after a create or a delete.
- **Security is enforced in Apex.** Classes run `with sharing`, queries and DML use user mode, and the permission set is
  the single place that grants access. A user without it gets a readable message, not a crash.
- **Out-of-date answers are ignored.** Every request takes a number; an answer is used only if no newer request started,
  so two quick clicks can never show the older page.
- **Apex classes sent back from the browser need getters and setters** on every field, as well as `@AuraEnabled`. Without
  them the rows arrive empty. The data classes in `DogBreedController` explain this.
- **Bulk actions report each row.** `Database.insert` and `Database.delete` run with partial success, so one bad row does not
  stop the others, and the result carries the counts and the reasons.

## Known limits and next steps

- Each page change inside a search repeats the full read of the list. Caching the list (for example in Platform Cache)
  would remove those callouts; it was left out to keep the design simple.
- The search matches the breed name only, as the brief asks. Searching the description or the origin would be a small
  change in `DogBreedPageLoader`.
- The Jest tests run the components against mocks. They do not replace a look at the real page in the org, for example
  for the table layout on a narrow window.
