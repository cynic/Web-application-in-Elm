module SurveyFormHttp exposing (decodeApiResponse, stringToInt)

import Http
import Json.Decode as D


stringToInt : String -> Int
stringToInt value =
    String.toInt value |> Maybe.withDefault 0


decodeApiResponse : Http.Response String -> Result String Int
decodeApiResponse response =
    case response of
        Http.GoodStatus_ _ body ->
            case D.decodeString (D.field "id" D.string) body of
                Ok id ->
                    Ok (stringToInt id)

                Err _ ->
                    Err "Unexpected server response."

        Http.BadStatus_ _ body ->
            Err (decodeErrorBody body)

        Http.BadUrl_ _ ->
            Err "Invalid form URL."

        Http.Timeout_ ->
            Err "Request timed out. Check whether the record was saved."

        Http.NetworkError_ ->
            Err "Network error. Check whether the record was saved."


decodeErrorBody : String -> String
decodeErrorBody body =
    D.decodeString
        (D.oneOf
            [ D.field "message" D.string
            , D.field "error" D.string
            ]
        )
        body
        |> Result.withDefault "Unable to save the record."
