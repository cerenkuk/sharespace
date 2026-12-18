FROM mcr.microsoft.com/dotnet/sdk:9.0 AS build
WORKDIR /src
COPY backend/src/ShareSpace.Api/ShareSpace.Api.csproj backend/src/ShareSpace.Api/
RUN dotnet restore backend/src/ShareSpace.Api/ShareSpace.Api.csproj
COPY backend/src/ShareSpace.Api/ backend/src/ShareSpace.Api/
RUN dotnet publish backend/src/ShareSpace.Api/ShareSpace.Api.csproj -c Release --no-restore -o /out /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:9.0
WORKDIR /app
COPY --from=build /out .
RUN mkdir -p /app/wwwroot/uploads/profiles /app/uploads/items && chown -R app:app /app
USER app
ENV ASPNETCORE_ENVIRONMENT=Production
ENV ASPNETCORE_HTTP_PORTS=10000
EXPOSE 10000
ENTRYPOINT ["dotnet", "ShareSpace.Api.dll"]
