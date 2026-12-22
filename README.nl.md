<img src="docs/icon.png" width="128" alt="">

# RoomBridge

Speel het geluid van één Mac-app op meerdere AirPlay-speakers tegelijk. [English](README.md)

Speel bijvoorbeeld muziek uit Spotify op je Mac af op meerdere AirPlay-speakers in huis. Met de Spotify-app voor Mac zelf kan dat niet: daar kun je maar op één AirPlay-speaker tegelijk afspelen.

RoomBridge vangt het geluid op van de app die je kiest, biedt het als stream aan op je eigen Mac en laat de app Muziek die stream afspelen. Muziek kan naar meerdere speakers tegelijk sturen.

## Wat je nodig hebt

- macOS 14.4 of nieuwer, Apple silicon of Intel
- De app Muziek die bij macOS hoort (een abonnement is niet nodig)
- Een of meer AirPlay-speakers

## Installeren

1. Download `RoomBridge-1.0.0.zip` van de [Releases-pagina](https://github.com/stefan3189/RoomBridge/releases/latest) en open het bestand.
2. Sleep RoomBridge naar Apps en open de app. macOS blokkeert hem de eerste keer, omdat deze versie niet door Apple is genotariseerd. Sluit de melding.
3. Ga naar Systeeminstellingen → Privacy en beveiliging, scrol naar de melding over RoomBridge en klik op **Open toch**. Dat hoeft maar één keer per versie.

Doe dit alleen met een versie uit dit project. Je kunt de app ook zelf bouwen; dan krijg je de waarschuwing niet. Je hebt de Xcode Command Line Tools met Swift 6 of nieuwer nodig:

```bash
./build.sh
```

## Gebruik

1. Open RoomBridge.
2. Speel iets af in de app die je wilt horen en kies die app bij **Geluid van**.
3. Klik op **Start** en vink je speakers aan.

De eerste keer vraagt macOS toestemming om systeemaudio op te nemen en om Muziek te bedienen. Beide zijn nodig. Je kunt ze wijzigen via Systeeminstellingen → Privacy en beveiliging.

## Goed om te weten

- De speakers lopen een paar seconden achter. RoomBridge is dus geschikt voor muziek, niet voor video of gesprekken.
- Safari kun je niet kiezen, omdat macOS het geluid daarvan via een gedeeld systeemproces afspeelt. Andere browsers hebben een eigen vermelding.
- Herstart je de bron-app, dan koppelt RoomBridge vanzelf opnieuw.
- RoomBridge bewaart geen geluid en maakt geen contact met servers op internet. Zie [PRIVACY.md](PRIVACY.md).

## Juridisch

Uitgebracht onder de [MIT-licentie](LICENSE). Het icoon is een eigen ontwerp.

RoomBridge is voor persoonlijk gebruik. De app neemt niets op, downloadt niets en verwijdert geen kopieerbeveiliging. Je bent zelf verantwoordelijk voor het naleven van de voorwaarden van de dienst waarnaar je luistert; voor openbaar afspelen is meestal een aparte licentie nodig.

AirPlay, Apple Music, Mac, macOS en Safari zijn handelsmerken van Apple Inc., geregistreerd in de VS en andere landen en regio's. Spotify is een handelsmerk van Spotify AB. RoomBridge is een onafhankelijke app en is niet verbonden aan of goedgekeurd door Apple Inc. of een muziekdienst.
