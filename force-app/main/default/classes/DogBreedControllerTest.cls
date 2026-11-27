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
}
