/**
 * @description Builds the page the table asks for: A to Z, Z to A, or the matches of a search. The Dog API sends its
 * list from A to Z and can neither sort nor search, so A to Z is one API page, Z to A is cut from the end of the list,
 * and a search reads the whole list and filters it.
 */
public with sharing class DogBreedPageLoader {
  /**
   * The A to Z direction, the value the table itself sends.
   */
  public static final String ASCENDING = 'asc';

  /**
   * The Z to A direction.
   */
  public static final String DESCENDING = 'desc';

  private static final Integer PAGE_SIZE = DogApiClient.PAGE_SIZE;

  /**
   * @description Loads one page of breeds sorted by breed name, and filtered by the search if there is one.
   * @param pageNumber The page to load; a missing or non-positive value loads page 1.
   * @param sortDirection "asc" for A to Z or "desc" for Z to A; a missing or empty value means A to Z.
   * @param searchTerm The words to look for in the breed names; a missing or blank value means no search. Every word
   * has to be found in the name, and capitals do not matter.
   * @return The page of breeds with its paging information.
   */
  public static DogBreedTypes.BreedPage load(Integer pageNumber, String sortDirection, String searchTerm) {
    Integer requestedPage = toValidPage(pageNumber);

    // Checked before any callout, so none is wasted on a request that cannot be answered
    requireKnownDirection(sortDirection);

    if (!String.isBlank(searchTerm)) {
      return loadSearchPage(requestedPage, sortDirection, searchTerm);
    }
    // A to Z is the API's own order
    if (String.isBlank(sortDirection) || sortDirection == ASCENDING) {
      return DogApiClient.getPage(requestedPage);
    }
    return loadDescendingPage(requestedPage);
  }

  private static Integer toValidPage(Integer pageNumber) {
    return (pageNumber == null || pageNumber < 1) ? 1 : pageNumber;
  }

  // An unknown direction is a mistake of the caller: failing is better than guessing an order
  private static void requireKnownDirection(String sortDirection) {
    if (!String.isBlank(sortDirection) && sortDirection != ASCENDING && sortDirection != DESCENDING) {
      throw DogBreedErrors.build(
        String.format(System.Label.DogBreeds_SortDirectionInvalid, new List<Object>{ ASCENDING, DESCENDING })
      );
    }
  }

  // Reads every breed, keeps the matches in A to Z order and cuts the requested page out of them, from the end for
  // Z to A. The paging numbers describe the matches, not the whole list.
  private static DogBreedTypes.BreedPage loadSearchPage(Integer pageNumber, String sortDirection, String searchTerm) {
    List<String> words = searchTerm.trim().toLowerCase().split('\\s+');
    List<DogBreedTypes.BreedRow> matches = new List<DogBreedTypes.BreedRow>();
    for (DogBreedTypes.BreedRow breed : DogApiClient.getAllBreeds()) {
      if (matchesAllWords(breed, words)) {
        matches.add(breed);
      }
    }

    // There is always at least one page, even without matches
    Integer total = matches.size();
    DogBreedTypes.BreedPage page = new DogBreedTypes.BreedPage();
    page.currentPage = pageNumber;
    page.totalRecords = total;
    page.lastPage = Math.max(1, divide(total, PAGE_SIZE, RoundingMode.CEILING));
    page.nextPage = pageNumber < page.lastPage ? pageNumber + 1 : null;

    if (pageNumber > page.lastPage) {
      return page;
    }

    // Position i of the page is match i from A to Z, or match total - 1 - i from Z to A
    Boolean fromTheEnd = sortDirection == DESCENDING;
    Integer firstPosition = (pageNumber - 1) * PAGE_SIZE;
    Integer endPosition = Math.min(firstPosition + PAGE_SIZE, total);
    for (Integer position = firstPosition; position < endPosition; position++) {
      page.breeds.add(matches[fromTheEnd ? total - 1 - position : position]);
    }
    return page;
  }

  // Only the name is searched. A missing name counts as empty text, so it never matches by accident (a null written
  // into a text would become the word "null").
  private static Boolean matchesAllWords(DogBreedTypes.BreedRow breed, List<String> words) {
    String name = (breed.name ?? '').toLowerCase();
    for (String word : words) {
      if (!name.contains(word)) {
        return false;
      }
    }
    return true;
  }

  // The API only sends A to Z, so a Z to A page is cut from the end of the list and reversed. The wanted breeds sit
  // on at most two API pages, so three callouts are enough: one for the total, and the pages that hold them.
  private static DogBreedTypes.BreedPage loadDescendingPage(Integer pageNumber) {
    // Read for the total, and reused below if it also holds wanted breeds
    DogBreedTypes.BreedPage firstApiPage = DogApiClient.getPage(1);
    Integer total = firstApiPage.totalRecords;
    if (total == null) {
      throw DogBreedErrors.build(System.Label.DogBreeds_TotalUnknown);
    }

    DogBreedTypes.BreedPage page = new DogBreedTypes.BreedPage();
    page.currentPage = pageNumber;
    page.totalRecords = total;
    page.lastPage = divide(total, PAGE_SIZE, RoundingMode.CEILING);
    page.nextPage = pageNumber < page.lastPage ? pageNumber + 1 : null;

    // Positions in the A to Z list count from 0. Page 1 from Z to A holds the last PAGE_SIZE positions, page 2 the
    // PAGE_SIZE before them, and so on: this page covers startPosition up to, but not including, endPosition
    Integer endPosition = total - (pageNumber - 1) * PAGE_SIZE;
    if (endPosition <= 0) {
      return page;
    }
    Integer startPosition = Math.max(0, endPosition - PAGE_SIZE);

    // The API pages (counted from 1) that hold those positions
    Integer firstApiPageNumber = divide(startPosition, PAGE_SIZE, RoundingMode.FLOOR) + 1;
    Integer lastApiPageNumber = divide(endPosition - 1, PAGE_SIZE, RoundingMode.FLOOR) + 1;

    List<DogBreedTypes.BreedRow> joinedRows = new List<DogBreedTypes.BreedRow>();
    for (Integer apiPage = firstApiPageNumber; apiPage <= lastApiPageNumber; apiPage++) {
      DogBreedTypes.BreedPage source = apiPage == 1 ? firstApiPage : DogApiClient.getPage(apiPage);
      joinedRows.addAll(source.breeds);
    }

    // The joined rows start at the first position of the first page read, so the wanted ones start at "offset".
    // Never read past the rows really received, in case the API list changed between the calls.
    Integer offset = startPosition - (firstApiPageNumber - 1) * PAGE_SIZE;
    Integer stop = Math.min(offset + (endPosition - startPosition), joinedRows.size());

    // Walking backwards is what reverses them
    for (Integer i = stop - 1; i >= offset; i--) {
      page.breeds.add(joinedRows[i]);
    }
    return page;
  }

  // Apex has no integer division, so Decimal does the rounding
  private static Integer divide(Integer dividend, Integer divisor, RoundingMode mode) {
    Decimal quotient = dividend;
    return quotient.divide(divisor, 0, mode).intValue();
  }
}
