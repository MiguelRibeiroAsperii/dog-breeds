const { jestConfig } = require("@salesforce/sfdx-lwc-jest/config");

module.exports = {
  ...jestConfig,
  modulePathIgnorePatterns: ["<rootDir>/.localdevserver"],
  // Loads the real texts of the Custom Labels, so the tests check what the user reads
  setupFiles: ["<rootDir>/jest-mocks/labels.js"],
  // The files the coverage report measures: the code of every component, not its tests
  collectCoverageFrom: ["force-app/**/lwc/**/*.js", "!**/__tests__/**"]
};
