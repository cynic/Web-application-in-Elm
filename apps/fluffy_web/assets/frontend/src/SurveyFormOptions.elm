module SurveyFormOptions exposing
    ( AgentOption
    , FormOptions
    , ImplementerOption
    , LeafDamageScaleOption
    , PhenostageOption
    , RearingEntityOption
    , SiteOption
    , WeedOption
    , decoder
    )

import Json.Decode as D
import Json.Decode.Pipeline exposing (required)


type alias FormOptions =
    { sites : List SiteOption
    , weeds : List WeedOption
    , waterHyacinthWeed : Maybe WeedOption
    , siteInspectionWeeds : List WeedOption
    , agents : List AgentOption
    , implementers : List ImplementerOption
    , rearingEntities : List RearingEntityOption
    , plantPhenostages : List PhenostageOption
    , leafDamageScales : List LeafDamageScaleOption
    , surveyTypes : List String
    }


type alias SiteOption =
    { id : Int
    , name : String
    , legacySiteId : Maybe String
    , location : Maybe String
    , locationName : Maybe String
    , province : Maybe String
    , waterBody : Maybe String
    , riverSystem : Maybe String
    , countryId : Maybe String
    , regionId : Maybe String
    , municipalityId : Maybe String
    , qdgc : Maybe String
    , contactText : Maybe String
    , comments : Maybe String
    , latitude : Maybe Float
    , longitude : Maybe Float
    }


type alias WeedOption =
    { id : Int
    , name : String
    , scientificName : Maybe String
    , kind : String
    }


type alias AgentOption =
    { id : Int
    , code : Maybe String
    , name : String
    , scientificName : Maybe String
    }


type alias ImplementerOption =
    { id : Int
    , name : Maybe String
    , organisation : Maybe String
    }


type alias RearingEntityOption =
    { id : Int
    , name : String
    }


type alias PhenostageOption =
    { id : Int
    , code : String
    , description : Maybe String
    }


type alias LeafDamageScaleOption =
    { id : Int
    , code : String
    , description : Maybe String
    }


decoder : D.Decoder FormOptions
decoder =
    D.succeed FormOptions
        |> required "sites" (D.list siteDecoder)
        |> required "weeds" (D.list weedDecoder)
        |> required "waterHyacinthWeed" (D.nullable weedDecoder)
        |> required "siteInspectionWeeds" (D.list weedDecoder)
        |> required "agents" (D.list agentDecoder)
        |> required "implementers" (D.list implementerDecoder)
        |> required "rearingEntities" (D.list rearingEntityDecoder)
        |> required "plantPhenostages" (D.list phenostageDecoder)
        |> required "leafDamageScales" (D.list leafDamageScaleDecoder)
        |> required "surveyTypes" (D.list D.string)


siteDecoder : D.Decoder SiteOption
siteDecoder =
    D.succeed SiteOption
        |> required "id" D.int
        |> required "name" D.string
        |> required "legacySiteId" (D.nullable D.string)
        |> required "location" (D.nullable D.string)
        |> required "locationName" (D.nullable D.string)
        |> required "province" (D.nullable D.string)
        |> required "waterBody" (D.nullable D.string)
        |> required "riverSystem" (D.nullable D.string)
        |> required "countryId" (D.nullable D.string)
        |> required "regionId" (D.nullable D.string)
        |> required "municipalityId" (D.nullable D.string)
        |> required "qdgc" (D.nullable D.string)
        |> required "contactText" (D.nullable D.string)
        |> required "comments" (D.nullable D.string)
        |> required "latitude" (D.nullable D.float)
        |> required "longitude" (D.nullable D.float)


weedDecoder : D.Decoder WeedOption
weedDecoder =
    D.succeed WeedOption
        |> required "id" D.int
        |> required "name" D.string
        |> required "scientificName" (D.nullable D.string)
        |> required "kind" D.string


agentDecoder : D.Decoder AgentOption
agentDecoder =
    D.succeed AgentOption
        |> required "id" D.int
        |> required "code" (D.nullable D.string)
        |> required "name" D.string
        |> required "scientificName" (D.nullable D.string)


implementerDecoder : D.Decoder ImplementerOption
implementerDecoder =
    D.succeed ImplementerOption
        |> required "id" D.int
        |> required "name" (D.nullable D.string)
        |> required "organisation" (D.nullable D.string)


rearingEntityDecoder : D.Decoder RearingEntityOption
rearingEntityDecoder =
    D.succeed RearingEntityOption
        |> required "id" D.int
        |> required "name" D.string


phenostageDecoder : D.Decoder PhenostageOption
phenostageDecoder =
    D.succeed PhenostageOption
        |> required "id" D.int
        |> required "code" D.string
        |> required "description" (D.nullable D.string)


leafDamageScaleDecoder : D.Decoder LeafDamageScaleOption
leafDamageScaleDecoder =
    D.succeed LeafDamageScaleOption
        |> required "id" D.int
        |> required "code" D.string
        |> required "description" (D.nullable D.string)
