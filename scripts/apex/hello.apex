// Fetch the last page of breeds (page 29 of 29 at ten per page)
HttpRequest req = new HttpRequest();
req.setEndpoint('callout:Dog_API/breeds?page[number]=29&page[size]=10');
req.setMethod('GET');
HttpResponse res = new Http().send(req);
// Read it loosely, only to inspect it
Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
// Show the paging block, mainly to see what "next" looks like on the last page
System.debug('meta: ' + JSON.serialize(root.get('meta')));
// For each breed, show which of the fields we need are actually filled in
for (Object item : (List<Object>) root.get('data')) {
  Map<String, Object> attrs = (Map<String, Object>) ((Map<String, Object>) item).get('attributes');
  System.debug(
    attrs.get('name') +
      ' | life=' +
      (attrs.get('life') != null) +
      ' | male=' +
      (attrs.get('male_weight') != null) +
      ' | female=' +
      (attrs.get('female_weight') != null) +
      ' | origin=' +
      (attrs.get('origin') != null) +
      ' | hypo=' +
      (attrs.get('hypoallergenic') != null)
  );
}
