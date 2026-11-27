// Test class for DogBreedController. It tests the midpoint method, which is private, so we use @TestVisible to make it accessible to this test class.
@isTest
private class DogBreedControllerTest {
  // One row of the midpoint test table: the inputs and the expected result
  private class MidpointCase {
    public Decimal low;
    public Decimal high;
    public Integer decimalDigits;
    public Decimal expected;

    // Constructor
    public MidpointCase(Decimal low, Decimal high, Integer decimalDigits, Decimal expected) {
      this.low = low;
      this.high = high;
      this.decimalDigits = decimalDigits;
      this.expected = expected;
    }
  }

  // Every case calls midpoint and compares the result; the message names the case that fails
  @IsTest
  static void midpointReturnsRoundedMidpointOrNull() {
    List<MidpointCase> cases = new List<MidpointCase>{
      // 13.5 rounds half up to a whole 14
      new MidpointCase(12, 15, 0, 14),
      // 25.25 rounds half up to 25.3 at one decimal
      new MidpointCase(20, 30.5, 1, 25.3),
      // 12 exactly, so nothing to round
      new MidpointCase(10, 14, 0, 12),
      // A missing minimum means no range
      new MidpointCase(null, 15, 0, null),
      // A missing maximum means no range
      new MidpointCase(12, null, 0, null)
    };

    // Run each case and assert the result is as expected
    for (MidpointCase testCase : cases) {
      Decimal actual = DogBreedController.midpoint(testCase.low, testCase.high, testCase.decimalDigits);
      Assert.areEqual(
        testCase.expected,
        actual,
        'midpoint(' + testCase.low + ', ' + testCase.high + ', ' + testCase.decimalDigits + ')'
      );
    }
  }
  // Reads a saved Dog API response from the static resources
  private static String fixture(String resourceName) {
    return [SELECT Body FROM StaticResource WHERE Name = :resourceName LIMIT 1].Body.toString();
  }

  @IsTest
  static void parseMapsAFullBreed() {
    DogBreedController.BreedPage page = DogBreedController.parse(fixture('DogApiFirstPage'));

    // The saved first page holds three breeds
    Assert.areEqual(3, page.breeds.size());

    // The first is a real breed with every field present
    DogBreedController.BreedRow row = page.breeds[0];
    Assert.areEqual('036feed0-da8a-42c9-ab9a-57449b530b13', row.externalId);
    Assert.areEqual('Affenpinscher', row.name);
    Assert.isTrue(row.description.startsWith('The Affenpinscher'), 'The description is copied');
    Assert.areEqual(15.0, row.averageLifespan, '(14 + 16) / 2');
    Assert.areEqual(5.0, row.maleAverageWeight, '(4 + 6) / 2');
    Assert.areEqual(5.0, row.femaleAverageWeight, '(4 + 6) / 2');
    Assert.isTrue(row.hypoallergenic);
    Assert.areEqual('Germany', row.originCountry);
    Assert.isNull(row.recordId, 'Matching against the org happens later');
  }

  @IsTest
  static void parseRoundsHalfValuesUp() {
    DogBreedController.BreedRow row = DogBreedController.parse(fixture('DogApiFirstPage')).breeds[1];

    Assert.areEqual(14.0, row.averageLifespan, '(12 + 15) / 2 = 13.5 rounds half up to 14');
    Assert.areEqual(25.3, row.maleAverageWeight, '(20 + 30.5) / 2 = 25.25 rounds half up to 25.3');
    Assert.areEqual(21.5, row.femaleAverageWeight, '(18 + 25) / 2');
    Assert.isFalse(row.hypoallergenic);
    Assert.areEqual('Portugal', row.originCountry);
  }

  @IsTest
  static void parseKeepsMissingValuesEmpty() {
    DogBreedController.BreedRow row = DogBreedController.parse(fixture('DogApiFirstPage')).breeds[2];

    // The name is there, everything else the API left out stays empty
    Assert.areEqual('Sample Sparse Breed', row.name);
    Assert.isNull(row.averageLifespan);
    Assert.isNull(row.maleAverageWeight);
    Assert.isNull(row.femaleAverageWeight);
    Assert.isNull(row.originCountry);
    Assert.isFalse(row.hypoallergenic, 'A missing flag is saved as false');
  }

  @IsTest
  static void parseReadsPagingOnTheFirstPage() {
    DogBreedController.BreedPage page = DogBreedController.parse(fixture('DogApiFirstPage'));

    Assert.areEqual(1, page.currentPage);
    Assert.areEqual(2, page.nextPage);
    Assert.areEqual(29, page.lastPage);
    Assert.areEqual(283, page.totalRecords);
  }

  @IsTest
  static void parseHandlesTheLastPageWithoutNextAndLast() {
    DogBreedController.BreedPage page = DogBreedController.parse(fixture('DogApiLastPage'));

    Assert.areEqual(1, page.breeds.size());
    Assert.areEqual(29, page.currentPage);
    Assert.isNull(page.nextPage, 'There is no page after the last one');
    Assert.areEqual(29, page.lastPage, 'The API sends no "last", so it is the current page');
    Assert.areEqual(283, page.totalRecords);
    Assert.areEqual(11.0, page.breeds[0].averageLifespan, '(10 + 12) / 2');
  }
}
