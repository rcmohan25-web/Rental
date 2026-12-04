# fake/

In-memory fakes of every repository interface. They follow the same rules and error codes as the SQL, so the apps
run offline and widget tests stay fast. `FakeBookingStore` is the shared fake database (with demo cases for every admin
queue); `FakeIdentityStore` holds accounts and ID submissions (admin@sapati.test / admin12345). Owner: the interface owner.
