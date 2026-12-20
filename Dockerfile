# ============================================================
# BUILD STAGE
# ============================================================

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build

WORKDIR /src

COPY global.json ./

COPY src/Shop.Catalog/Shop.Catalog.csproj \
     src/Shop.Catalog/

RUN dotnet restore src/Shop.Catalog/Shop.Catalog.csproj

COPY src/Shop.Catalog/ src/Shop.Catalog/

RUN dotnet publish src/Shop.Catalog/Shop.Catalog.csproj \
    --configuration Release \
    --no-restore \
    --output /app/publish \
    /p:UseAppHost=false


# ============================================================
# TEST STAGE
# ============================================================

FROM build AS test

COPY tests/Shop.Catalog.Tests/ tests/Shop.Catalog.Tests/

RUN dotnet test tests/Shop.Catalog.Tests/Shop.Catalog.Tests.csproj \
    --configuration Release \
    --logger "console;verbosity=normal"


# ============================================================
# RUNTIME STAGE
# ============================================================

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime

WORKDIR /app

ENV ASPNETCORE_ENVIRONMENT=Production \
    ASPNETCORE_HTTP_PORTS=8080 \
    DOTNET_EnableDiagnostics=0

COPY --from=build /app/publish/ ./

USER $APP_UID

EXPOSE 8080

ENTRYPOINT ["dotnet", "Shop.Catalog.dll"]
