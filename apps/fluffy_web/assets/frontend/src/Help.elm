module Help exposing (main)

import Html exposing (..)
import Html.Attributes exposing (..)


main : Html msg
main =
    div [ class "help-page site-content-width animate-fade-in" ]
        [ h1 [] [ text "Help" ]
        , p [ class "help-intro" ]
            [ text "Use the CBC data portal to browse survey records, add new observations, and manage reference data. "
            , text "Most data entry tools require you to sign in with your Google account."
            ]
        , div [ class "help-grid", id "data-entry" ]
            [ helpCard
                "Browse data"
                [ p [] [ text "Search the survey collection or open the combined survey view to compare records." ]
                , helpLink "/surveys" "Open the survey collection"
                , helpLink "/combined" "Open combined survey data"
                , helpLink "/records" "Open reference records"
                ]
            , helpCard
                "Add survey data"
                [ p [] [ text "Choose an online form for new observations or upload a CSV file for bulk data." ]
                , helpLink "/uploadpage" "Open the upload overview"
                , helpLink "/uploading?form=site-inspection" "Site inspection form"
                , helpLink "/uploading?form=survey-weeds-agents" "Survey weeds and agents form"
                , helpLink "/uploading?form=water-hyacinth" "Water hyacinth form"
                , helpLink "/uploading?form=agent-release" "Agent release form"
                , helpLink "/uploading?form=site-admin" "Site administration form"
                , helpLink "/csvupload?collection=Surveys&return=%2Fuploadpage" "Upload a CSV file"
                , helpLink "/help/csv" "CSV format guide"
                ]
            , helpCard
                "Sites and reference data"
                [ p [] [ text "Site and location records provide the locality context for surveys." ]
                , helpLink "/records/sites" "Browse sites"
                , helpLink "/records/locations" "Browse locations"
                , helpLink "/records/countries" "Browse countries"
                , helpLink "/records/continents" "Browse continents"
                ]
            , helpCard
                "Accounts and access"
                [ p [] [ text "Data entry and administrative tools use role-based access." ]
                , p []
                    [ text "Sign in to contribute observations. Administrators can review and approve surveys, import the CBC workbook, and manage implementers." ]
                , helpLink "/auth/google" "Sign in with Google"
                ]
            , helpCard
                "Review and administration"
                [ p [] [ text "Administrators can review pending survey records and import the historical CBC workbook." ]
                , helpLink "/surveys" "Review and approve surveys"
                , helpLink "/admin/migration" "Open the workbook migration tool"
                , helpLink "/records/implementers" "Manage implementers"
                ]
            , helpCard
                "Resources and contact"
                [ p [] [ text "Find publications, annual reports, and ways to contact the CBC team." ]
                , helpLink "/publish" "Open resources"
                , helpLink "/api/annual-reports" "View annual reports"
                , helpLink "/contact" "Contact the CBC"
                ]
            ]
        ]


helpCard : String -> List (Html msg) -> Html msg
helpCard titleText content =
    section [ class "help-card" ]
        (h2 [] [ text titleText ] :: content)


helpLink : String -> String -> Html msg
helpLink destination label =
    p []
        [ a [ href destination ] [ text label ] ]
