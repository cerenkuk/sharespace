# PostgreSQL development setup

The application uses PostgreSQL through Npgsql and EF Core. SQLite is retained
only in lightweight relational tests; these tests do not prove PostgreSQL compatibility.

Create a local `sharespace` database and user. Supply the full connection string
using host port `55432` when using the provided Compose file. PostgreSQL inside
the container still listens on `5432`. Supply the connection string
through `ConnectionStrings__ShareSpace` in the process environment, including the
password. Never commit a real password. The API applies EF migrations at startup.

The previous SQLite files are preserved and ignored by Git. They are not imported
automatically. Coordinate user/item ID types and migration ownership with the team
before merging the four modules.
