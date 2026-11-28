/**
 * @description Builds the page of breeds the table asks for, in the sort direction the user chose and, if the user
 * searched, only the breeds that match. The Dog API sends its list from A to Z and can neither sort nor search, so
 * A to Z is one API page, Z to A is cut from the end of the list, and a search reads the whole list and filters it.
 */
public with sharing class DogBreedPageLoader {
  /**
   * The text the component sends for the A to Z direction; it is the value the table itself uses.
   */
  public static final String ASCENDING = 'asc';

  /**
   * The text the component sends for the Z to A direction.
   */
  public static final String DESCENDING = 'desc';

  // How many breeds one page holds, the same number the API client asks the API for
  private static final Integer PAGE_SIZE = DogApiClient.PAGE_SIZE;

  /**
   * @description Loads one page of breeds sorted by breed name. Without a search, the API sends the breeds from A to
   * Z, so ascending is its own page; descending is cut from the end of that list and reversed, which needs at most
   * three callouts instead of reading every page. With a search, the whole list is read and filtered first.
   * @param pageNumber The page to load; a missing or non-positive value loads page 1.
   * @param sortDirection "asc" for A to Z or "desc" for Z to A; a missing or empty value means A to Z.
   * @param searchTerm The words to look for in the name, description and origin of the breeds; a missing or blank
   * value means no search. Every word has to be found, and capitals do not matter.
   * @return The page of breeds with its paging information.
   */
  public static DogBreedController.BreedPage load(Integer pageNumber, String sortDirection, String searchTerm) {
    Integer requestedPage = toValidPage(pageNumber);

    // It is checked first so that no callout is wasted on a request that cannot be answered
    requireKnownDirection(sortDirection);

    // A search works on the whole list, whatever the direction
    if (!String.isBlank(searchTerm)) {
      return loadSearchPage(requestedPage, sortDirection, searchTerm);
    }

    // A to Z is the order of the API itself, so it is the answer when no direction was given
    if (String.isBlank(sortDirection) || sortDirection == ASCENDING) {
      return DogApiClient.getPage(requestedPage);
    }

    // Z to A is built from the end of that list
    return loadDescendingPage(requestedPage);
  }

  // Page numbers start at 1; anything missing or lower falls back to the first page
  private static Integer toValidPage(Integer pageNumber) {
    return (pageNumber == null || pageNumber < 1) ? 1 : pageNumber;
  }

  // Anything but the two known directions (or none, which means A to Z) is a mistake of the caller: failing is better
  // than guessing an order
  private static void requireKnownDirection(String sortDirection) {
    if (!String.isBlank(sortDirection) && sortDirection != ASCENDING && sortDirection != DESCENDING) {
      throw DogBreedErrors.build('The sort direction must be "' + ASCENDING + '" or "' + DESCENDING + '".');
    }
  }

  // Builds one page of the breeds that match the search. The API cannot search, so every breed is read, the matching
  // ones are kept in the order of the API (A to Z), and the requested page is cut out of that list, from its end when
  // the direction is Z to A. The paging numbers describe the matches, not the whole list.
  private static DogBreedController.BreedPage loadSearchPage(
    Integer pageNumber,
    String sortDirection,
    String searchTerm
  ) {
    // Lower case and split on spaces, so "GOLD retr" finds "Golden Retriever"
    List<String> words = searchTerm.trim().toLowerCase().split('\\s+');
    List<DogBreedController.BreedRow> matches = new List<DogBreedController.BreedRow>();
    for (DogBreedController.BreedRow breed : DogApiClient.getAllBreeds()) {
      if (matchesAllWords(breed, words)) {
        matches.add(breed);
      }
    }

    // The same paging numbers an API page carries, worked out for the matches; there is always at least one page
    Integer total = matches.size();
    DogBreedController.BreedPage page = new DogBreedController.BreedPage();
    page.currentPage = pageNumber;
    page.totalRecords = total;
    page.lastPage = Math.max(1, divide(total, PAGE_SIZE, RoundingMode.CEILING));
    page.nextPage = pageNumber < page.lastPage ? pageNumber + 1 : null;

    // A page beyond the last one has nothing to show
    if (pageNumber > page.lastPage) {
      return page;
    }

    // Position i of the shown list is breed i of the matches from A to Z, or breed total - 1 - i from Z to A
    Boolean fromTheEnd = sortDirection == DESCENDING;
    Integer firstPosition = (pageNumber - 1) * PAGE_SIZE;
    Integer endPosition = Math.min(firstPosition + PAGE_SIZE, total);
    for (Integer position = firstPosition; position < endPosition; position++) {
      page.breeds.add(matches[fromTheEnd ? total - 1 - position : position]);
    }
    return page;
  }

  // True when every word is found in the name, the description or the origin of the breed. A missing value counts as
  // empty text, so it can never match by accident (joining a null directly would write the word "null").
  private static Boolean matchesAllWords(DogBreedController.BreedRow breed, List<String> words) {
    List<String> parts = new List<String>{ breed.name ?? '', breed.description ?? '', breed.originCountry ?? '' };
    String text = String.join(parts, ' ').toLowerCase();
    for (String word : words) {
      if (!text.contains(word)) {
        return false;
      }
    }
    return true;
  }

  // Builds one page of the list read from Z to A. The API only sends the list from A to Z, so the page is cut out of
  // the end of that list and reversed. The breeds we want sit on at most two API pages, so three callouts are enough:
  // one to learn how many breeds there are, and the pages that hold the wanted breeds.
  private static DogBreedController.BreedPage loadDescendingPage(Integer pageNumber) {
    // The first API page is read to learn the total; it is reused below if it also holds wanted breeds
    DogBreedController.BreedPage firstApiPage = DogApiClient.getPage(1);
    Integer total = firstApiPage.totalRecords;
    if (total == null) {
      throw DogBreedErrors.build(
        'The Dog API did not say how many breeds it has, so the list cannot be sorted Z to A.'
      );
    }

    // The page we build carries the same paging numbers as an API page, worked out here
    DogBreedController.BreedPage page = new DogBreedController.BreedPage();
    page.currentPage = pageNumber;
    page.totalRecords = total;
    page.lastPage = divide(total, PAGE_SIZE, RoundingMode.CEILING);
    page.nextPage = pageNumber < page.lastPage ? pageNumber + 1 : null;

    // Positions in the A to Z list are counted from 0. Page 1 of the Z to A list holds the last PAGE_SIZE positions,
    // page 2 the PAGE_SIZE before them, and so on: this page covers startPosition up to, but not including, endPosition
    Integer endPosition = total - (pageNumber - 1) * PAGE_SIZE;
    // A page beyond the beginning of the list has nothing to show
    if (endPosition <= 0) {
      return page;
    }
    Integer startPosition = Math.max(0, endPosition - PAGE_SIZE);

    // The API pages (numbered from 1) that hold those positions
    Integer firstApiPageNumber = divide(startPosition, PAGE_SIZE, RoundingMode.FLOOR) + 1;
    Integer lastApiPageNumber = divide(endPosition - 1, PAGE_SIZE, RoundingMode.FLOOR) + 1;

    // Read those pages in order, joining their rows into one A to Z list; page 1 is already in hand
    List<DogBreedController.BreedRow> joinedRows = new List<DogBreedController.BreedRow>();
    for (Integer apiPage = firstApiPageNumber; apiPage <= lastApiPageNumber; apiPage++) {
      DogBreedController.BreedPage source = apiPage == 1 ? firstApiPage : DogApiClient.getPage(apiPage);
      joinedRows.addAll(source.breeds);
    }

    // The joined list starts at the first position of the first page we read, so the wanted rows start at "offset"
    Integer offset = startPosition - (firstApiPageNumber - 1) * PAGE_SIZE;
    // Never read past the rows we really received, in case the API list changed between the calls
    Integer stop = Math.min(offset + (endPosition - startPosition), joinedRows.size());

    // Walking the wanted rows from the last to the first is what reverses them
    for (Integer i = stop - 1; i >= offset; i--) {
      page.breeds.add(joinedRows[i]);
    }
    return page;
  }

  // Divides two whole numbers and rounds the result as asked; Apex has no integer division, so Decimal does the work
  private static Integer divide(Integer dividend, Integer divisor, RoundingMode mode) {
    Decimal quotient = dividend;
    return quotient.divide(divisor, 0, mode).intValue();
  }
}
