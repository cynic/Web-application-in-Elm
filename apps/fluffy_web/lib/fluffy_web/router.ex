defmodule FluffyWeb.Router do
  use FluffyWeb, :router

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(FluffyWeb.Plugs.PageContext)
    plug(:fetch_live_flash)
    plug(:put_root_layout, html: {FluffyWeb.Layouts, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
  end

  pipeline :api do
    plug(:fetch_session)
    plug(:accepts, ["json"])
  end

  # Suggestion: make a pipeline that only allows authenticated users. (You might need to make a plug).
  # Then you can throw ALL of your authenticated routes into that, and you shouldn't need to worry
  # about manually authenticated a user.

  pipeline :authenticated do
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(FluffyWeb.Plugs.Authentication)
  end

  pipeline :admin_only do
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:put_secure_browser_headers)
    plug(FluffyWeb.Plugs.Authentication)
    plug(FluffyWeb.Plugs.AdminOnly)
  end

  scope "/", FluffyWeb do
    pipe_through(:browser)

    get("/", PageController, :home, private: %{:javascript => "home"})
    get("/publish", PageController, :home, private: %{:javascript => "publish_data"})
    get("/help", PageController, :home, private: %{:javascript => "help"})
    get("/help/csv", PageController, :csv_guide)
    get("/home", PageController, :home, private: %{:javascript => "home"})
    get("/contact", PageController, :home, private: %{:javascript => "contact"})
    get("/auth/google", GoogleAuthController, :request)
    get("/auth/google/callback", GoogleAuthController, :callback)
    get("/records", PageController, :home, private: %{:javascript => "records"})
    get("/records/sites", PageController, :home, private: %{:javascript => "sites"})
    get("/records/locations", PageController, :home, private: %{:javascript => "locations"})
    get("/records/continents", PageController, :home, private: %{:javascript => "continents"})
    get("/records/countries", PageController, :home, private: %{:javascript => "countries"})
    get("/logout", GoogleAuthController, :logout)
    get("/documents/:id", MongoDBController, :show_html)
    get("/image/:id", MongoDBController, :get_image)
    get("/publication/:id", MongoDBController, :get_publication)
    get("/surveys", PageController, :home, private: %{:javascript => "surveys"})
    get("/surveys/:survey_id", PageController, :home, private: %{javascript: "survey_details"})
    # Separate combined survey listing; cards open the enriched SurveyDetails view.
    get("/combined", PageController, :home, private: %{:javascript => "combined_surveys"})
  end

  scope "/", FluffyWeb do
    # Requires authentication
    pipe_through([:browser, :authenticated])
    get("/uploading", PageController, :survey_forms, private: %{:javascript => "survey_forms"})
    post("/uploading", PageController, :upload)
    post("/uploading/site-inspection", PageController, :create_site_inspection)
    post("/uploading/survey-weeds-agents", PageController, :create_survey)
    post("/uploading/water-hyacinth", PageController, :create_water_hyacinth)
    post("/uploading/agent-release", PageController, :create_agent_release)
    post("/uploading/sites", PageController, :save_site)

    get("/uploading/legacy", PageController, :uploading,
      private: %{:javascript => "uploading_data"}
    )

    post("/uploading/legacy", PageController, :upload)
    get("/csvupload", PageController, :home, private: %{:javascript => "csvupload"})
    post("/csvupload", MongoDBController, :upload_csv)
    get("/uploadpage", PageController, :home, private: %{:javascript => "upload_page"})
    post("/Mongodb/upload_csv", MongoDBController, :upload_csv)
    post("/documents/:id/update", MongoDBController, :update_document)
    # Reverse geocode coordinates into province and country
    get("/geocode/reverse", GeocodingController, :reverse)
    post("/documents/:id/delete", MongoDBController, :delete_document)
  end

  scope "/", FluffyWeb do
    pipe_through([:browser, :admin_only])
    post("/api/Mongodb/approve_document/:id", MongoDBController, :approve)
    get("/admin/migration", MigrationController, :index)
    get("/admin/migration/review", MigrationController, :review)
    get("/admin/migration/jobs/:id", MigrationController, :job)
    get("/admin/migration/drive/connect", DriveAuthController, :connect)
    get("/admin/migration/drive/callback", DriveAuthController, :callback)
    get("/records/implementers", PageController, :home, private: %{javascript: "implementers"})
    post("/admin/migration/validate", MigrationController, :validate)
    post("/admin/migration/import", MigrationController, :import)
  end

  # Other scopes may use custom stacks.
  scope "/api", FluffyWeb do
    pipe_through(:api)

    # Route for searching documents for text
    get("/Mongodb/document/search", MongoDBController, :search)

    get("/Mongodb/document/search/export", MongoDBController, :export_search_csv)

    # Route for retrieving a document
    get("/Mongodb/documents/:id", MongoDBController, :show)

    get("/documents/:db_name", MongoDBController, :fetch_documents)

    # Getting all the docs
    get("/Mongodb/document", MongoDBController, :all)

    # Add a route for uploading CSV files
    get("/rhodes", MongoDBController, :to_rhodes)

    # Add a route for viewing the calender
    get("/calendar", MongoDBController, :to_calendar)

    get("/annual-reports", MongoDBController, :to_annual_reports)

    get("/publications", MongoDBController, :to_publications)

    get("/news", MongoDBController, :to_news)

    get("/facebook", MongoDBController, :to_facebook)

    get("/linkedIn", MongoDBController, :to_linkedin)

    get("/instagram", MongoDBController, :to_instagram)

    get("/x", MongoDBController, :to_x)

    # Get approved documents
    get("/Mongodb/approved_documents", MongoDBController, :approved)

    # See unapproved documents
    get("/Mongodb/unapproved_documents", MongoDBController, :unapproved)

    post("/contact", ContactController, :create)

    get("/query/surveys/:survey_id", QueryController, :survey_details)
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:fluffy_web, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through(:browser)

      live_dashboard("/dashboard", metrics: FluffyWeb.Telemetry)
      forward("/mailbox", Plug.Swoosh.MailboxPreview)
    end
  end
end
