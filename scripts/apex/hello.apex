for (Integer pageNumber : new List<Integer>{ 1, 29 }) {
  DogBreedController.BreedPage page = DogBreedController.getBreedPage(pageNumber, true);
  List<String> names = new List<String>();
  for (DogBreedController.BreedRow row : page.breeds) {
    names.add(row.name);
  }
  System.debug('Z to A page ' + pageNumber + ': ' + String.join(names, ' | '));
}
