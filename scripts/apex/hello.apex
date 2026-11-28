String body = '[{"externalId":"e7e99424","name":"Akita","description":"A dog","averageLifespan":12,"maleAverageWeight":47.5,"femaleAverageWeight":42.5,"hypoallergenic":false,"originCountry":"Japan"}]';
List<DogBreedController.BreedRow> rows = (List<DogBreedController.BreedRow>) JSON.deserialize(
  body,
  List<DogBreedController.BreedRow>.class
);
System.debug(
  'CHECK name=' +
    rows[0].name +
    ' externalId=' +
    rows[0].externalId +
    ' lifespan=' +
    rows[0].averageLifespan +
    ' origin=' +
    rows[0].originCountry
);
DogBreedController.ActionResult result = DogBreedController.createBreeds(rows);
System.debug('CHECK success=' + result.successCount + ' failure=' + result.failureCount + ' errors=' + result.errors);
