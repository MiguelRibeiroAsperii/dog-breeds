public with sharing class DogBreedController {
  // The one place the API address lives, value cannot be changed
  private static final String ENDPOINT = 'https://dogapi.dog/api/v2/breeds';

  // How many breeds we ask the API for per page
  private static final Integer PAGE_SIZE = 10;

  // How long to wait for the API, in milliseconds: 20 seconds (the default is 10); after that we fail with a clear error
  private static final Integer TIMEOUT_MS = 20000;

  // One table row as the component sees it; "public class" so LWC can receive it
  public class BreedRow {
    // The API's UUID for this breed; the key that matches a row to its record in the org
    @AuraEnabled
    public String externalId;

    // The breed name; saved in the object's standard Name field
    @AuraEnabled
    public String name;

    // Free-text description
    @AuraEnabled
    public String description;

    // Midpoint of the API's life range, in whole years
    @AuraEnabled
    public Decimal averageLifespan;

    // Midpoint of the male weight range, in kg
    @AuraEnabled
    public Decimal maleAverageWeight;

    // Midpoint of the female weight range, in kg
    @AuraEnabled
    public Decimal femaleAverageWeight;

    // true if the API says the breed is hypoallergenic
    @AuraEnabled
    public Boolean hypoallergenic;

    // Country the breed comes from (origin.country in the API)
    @AuraEnabled
    public String originCountry;
  }

  // One page of results plus the paging information the footer buttons use
  public class BreedPage {
    // The rows; starts as an empty list so it is never null
    @AuraEnabled
    public List<BreedRow> breeds = new List<BreedRow>();

    // The page number we are on
    @AuraEnabled
    public Integer currentPage;

    // The next page number, or null on the last page
    @AuraEnabled
    public Integer nextPage;

    // The number of the last page
    @AuraEnabled
    public Integer lastPage;

    // Total number of breeds across all pages
    @AuraEnabled
    public Integer totalRecords;
  }
}
