/**
 * @description Shared helpers for the Dog Breeds tests: the fake Dog APIs, the test users, the standard test data and
 * the saved API responses. Each test class keeps its own @TestSetup method, which calls createStandardData.
 */
@IsTest
public class DogBreedTestSupport {
  /**
   * The API id of the Affenpinscher, the real breed in the saved first page
   */
  public static final String AFFENPINSCHER_ID = '036feed0-da8a-42c9-ab9a-57449b530b13';

  // How many users this transaction created; it keeps two users made in the same millisecond apart
  private static Integer usersCreated = 0;

  /**
   * @description A fake Dog API for tests: answers with the given status and body, or fails like a network error
   */
  public class DogApiMock implements HttpCalloutMock {
    private Integer status;
    private String body;
    private Boolean failsLikeANetworkError = false;
    // The request the code sent, kept so tests can check it
    public HttpRequest lastRequest;

    /**
     * @description Constructor: the status and body are what the API would have sent
     * @param status The HTTP status code the fake API answers with
     * @param body The response body the fake API sends
     */
    public DogApiMock(Integer status, String body) {
      this.status = status;
      this.body = body;
    }

    /**
     * @description A mock whose callout throws, as when the API cannot be reached
     * @return This mock, now set to fail like a network error
     */
    public DogApiMock unreachable() {
      this.failsLikeANetworkError = true;
      return this;
    }

    /**
     * @description The callout mock interface: returns the response or throws, and keeps the request for later
     * inspection
     * @param request The request the code under test sent
     * @return The fake response, or an exception when the mock is set to fail
     */
    public HttpResponse respond(HttpRequest request) {
      lastRequest = request;
      if (failsLikeANetworkError) {
        throw new CalloutException('Read timed out');
      }
      HttpResponse response = new HttpResponse();
      response.setStatusCode(status);
      response.setHeader('Content-Type', 'application/json');
      response.setBody(body);
      return response;
    }
  }

  /**
   * @description A fake Dog API that serves a generated list of breeds page by page, like the real API: breed number
   * n is called "Breed 0nn" and has the id "id-n", so the list is already in A to Z order. It remembers which pages
   * were asked for, so tests can check how many callouts a page costs. It honours the page size of the request, as the
   * real API does, and falls back to ten breeds per page when the request names none.
   */
  public class PagedDogApiMock implements HttpCalloutMock {
    private Integer total;
    // The API page numbers that were asked for, in the order of the requests
    public List<Integer> requestedPages = new List<Integer>();
    // The page sizes of those requests, in the same order
    public List<Integer> requestedSizes = new List<Integer>();

    /**
     * @description Constructor: the number of breeds the fake API has in total
     * @param total How many breeds the fake list holds
     */
    public PagedDogApiMock(Integer total) {
      this.total = total;
    }

    /**
     * @description The callout mock interface: builds the page that was asked for, with its paging block
     * @param request The request the code under test sent
     * @return The fake response holding the requested page
     */
    public HttpResponse respond(HttpRequest request) {
      // The page number sits between "page[number]=" and the next "&" of the endpoint
      Integer page = Integer.valueOf(request.getEndpoint().substringBetween('page[number]=', '&'));
      requestedPages.add(page);

      // The page size sits after "page[size]="; a request that does not name one gets ten breeds per page
      String sizeText = request.getEndpoint().substringAfter('page[size]=');
      Integer pageSize = String.isBlank(sizeText) ? 10 : Integer.valueOf(sizeText);
      requestedSizes.add(pageSize);

      // The requested number of breeds per page; the last page may hold fewer
      List<Object> items = new List<Object>();
      for (Integer position = (page - 1) * pageSize + 1; position <= Math.min(page * pageSize, total); position++) {
        items.add(
          new Map<String, Object>{
            'id' => 'id-' + position,
            'attributes' => new Map<String, Object>{ 'name' => 'Breed ' + String.valueOf(position).leftPad(3, '0') }
          }
        );
      }

      // Like the real API, "next" and "last" are left out on the last page
      Integer lastPage = Math.ceil(total / (pageSize * 1.0)).intValue();
      Map<String, Object> pagination = new Map<String, Object>{ 'current' => page, 'records' => total };
      if (page < lastPage) {
        pagination.put('next', page + 1);
        pagination.put('last', lastPage);
      }

      HttpResponse response = new HttpResponse();
      response.setStatusCode(200);
      response.setHeader('Content-Type', 'application/json');
      response.setBody(
        JSON.serialize(
          new Map<String, Object>{ 'data' => items, 'meta' => new Map<String, Object>{ 'pagination' => pagination } }
        )
      );
      return response;
    }
  }

  /**
   * @description Creates the standard test data: the user who has the Dog Breed permission set and one existing
   * breed, so tests that read the database or call getBreedPage do not depend on who runs them. Salesforce still
   * counts this data as uncommitted work, so tests that call out wrap the call in startTest and stopTest.
   */
  public static void createStandardData() {
    User manager = createUser('dogmgr', true);

    // Users and Dog Breed records cannot be created in the same context, so the breed is created as the manager
    System.runAs(manager) {
      insert new Dog_Breed__c(Name = 'Affenpinscher', External_Id__c = AFFENPINSCHER_ID);
    }
  }

  /**
   * @description The user created by createStandardData; tests run as this user to behave like a person with the
   * permission set
   * @return The user with the Dog Breed Manager permission set
   */
  public static User manager() {
    return [SELECT Id FROM User WHERE Alias = 'dogmgr' AND Username LIKE 'dogbreed.%' LIMIT 1];
  }

  /**
   * @description Creates a standard user without the Dog Breed permission set, who may not even read the records
   * @return The inserted user
   */
  public static User createOutsider() {
    return createUser('dogout', false);
  }

  /**
   * @description Creates a second user with the Dog Breed permission set, who owns none of the records of the
   * standard data and is not above their owner (test users have no role)
   * @return The inserted user
   */
  public static User createOtherManager() {
    return createUser('dogmgr2', true);
  }

  /**
   * @description Creates a user who may read Dog Breed records but not create, edit or delete them. The permission
   * set is built inside the test, so no extra metadata is needed.
   * @return The inserted user
   */
  public static User createReadOnlyUser() {
    User viewer = createUser('dogview', false);
    PermissionSet readOnly = new PermissionSet(Name = 'Dog_Breed_Read_Only_Test', Label = 'Dog Breed read only test');
    insert readOnly;
    insert new ObjectPermissions(ParentId = readOnly.Id, SobjectType = 'Dog_Breed__c', PermissionsRead = true);
    insert new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = readOnly.Id);
    return viewer;
  }

  /**
   * @description Reads a saved Dog API response from the static resources
   * @param resourceName The name of the static resource that holds the saved API response
   * @return The text of the saved response
   */
  public static String fixture(String resourceName) {
    return [SELECT Body FROM StaticResource WHERE Name = :resourceName LIMIT 1].Body.toString();
  }

  // Creates a standard user for runAs tests, with or without the Dog Breed permission set. The alias tells the users
  // apart, so manager() always finds the user of the standard data
  private static User createUser(String alias, Boolean withPermissionSet) {
    Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    // Usernames are unique across all orgs: the time and a counter make a clash with any other user very unlikely
    usersCreated++;
    String unique = String.valueOf(DateTime.now().getTime()) + '.' + usersCreated;
    User testUser = new User(
      Alias = alias,
      Email = 'dogbreed.' + unique + '@example.com',
      EmailEncodingKey = 'UTF-8',
      LastName = withPermissionSet ? 'Manager' : 'Outsider',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      ProfileId = standardProfile.Id,
      TimeZoneSidKey = 'Europe/Lisbon',
      Username = 'dogbreed.' + unique + '@example.com'
    );
    insert testUser;

    // The permission set is what lets this user read and write Dog Breed records
    if (withPermissionSet) {
      PermissionSet manager = [SELECT Id FROM PermissionSet WHERE Name = 'Dog_Breed_Manager' LIMIT 1];
      insert new PermissionSetAssignment(AssigneeId = testUser.Id, PermissionSetId = manager.Id);
    }
    return testUser;
  }
}
