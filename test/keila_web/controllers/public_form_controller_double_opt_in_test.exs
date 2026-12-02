defmodule KeilaWeb.PublicFormControllerDoubleOptInTest do
  use KeilaWeb.ConnCase
  require Keila

  alias Keila.Contacts
  alias Keila.Contacts.Contact
  alias Keila.Mailings.Message
  alias Keila.Repo
  import Ecto.Query
  @endpoint KeilaWeb.Endpoint

  describe "POST /forms/:id" do
    @describetag :double_opt_in
    test "submits form with double opt-in and sends opt-in email", %{conn: conn} do
      {conn, project} = with_login_and_project(conn, cloud_activate: true)

      form = insert_doi_form(project.id)

      params = params(:contact) |> Map.delete(:project_id)
      conn = post(conn, Routes.public_form_path(conn, :show, form.id), contact: params)
      assert html_response(conn, 200) =~ ~r{Please confirm your email}
      assert [] = Contacts.get_project_contacts(project.id)
      assert form_params = Repo.one(Contacts.FormParams)
      assert form_params.params["email"] == params["email"]
      assert form_params.ip == {127, 0, 0, 1}

      assert Repo.one(
               from m in Message,
                 where: m.form_params_id == ^form_params.id and m.status == :ready
             )
    end

    test "DOI is also required for existing contacts", %{conn: conn} do
      {conn, project} = with_login_and_project(conn, cloud_activate: true)

      contact = insert!(:contact, project_id: project.id, email: "existing@example.com")

      form = insert_doi_form(project.id)

      params = params(:contact, email: contact.email)
      conn = post(conn, Routes.public_form_path(conn, :show, form.id), contact: params)

      assert html_response(conn, 200) =~ ~r{Please confirm your email}
      assert contact == Contacts.get_contact(contact.id)
      assert form_params = Repo.one(Contacts.FormParams)
      assert form_params.params["email"] == contact.email

      assert Repo.one(
               from m in Message,
                 where: m.form_params_id == ^form_params.id and m.status == :ready
             )
    end

    test "redirects to double_opt_in_url if set", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id, %{double_opt_in_url: "https://example.com"})

      params = params(:contact) |> Map.delete(:project_id)
      conn = post(conn, Routes.public_form_path(conn, :show, form.id), contact: params)
      assert redirected_to(conn, 302) == form.settings.double_opt_in_url
    end

    test "stores the request without sending the opt-in email if sending is not allowed",
         %{conn: conn} do
      {conn, project} = with_login_and_project(conn, cloud_activate: true)
      form = insert_doi_form(project.id)

      email = "stewie@example.com"
      insert_n!(:contacts_form_params, 2, fn _n -> %{form_id: form.id, email: email} end)

      conn = post(conn, Routes.public_form_path(conn, :show, form.id), contact: %{email: email})

      assert html_response(conn, 200) =~ ~r{Please confirm your email}
      assert 3 == Repo.aggregate(Contacts.FormParams, :count)
      refute Repo.exists?(from m in Message, where: m.form_id == ^form.id)
    end
  end

  describe "GET /double-opt-in" do
    @describetag :double_opt_in
    test "shows confirmation page when form_params is recent", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)

      form = insert_doi_form(project.id)

      email = "test@example.com"
      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: email})

      form_params =
        form_params
        |> Ecto.Changeset.change(%{inserted_at: now()})
        |> Keila.Repo.update!()

      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        get(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac))

      assert html_response(conn, 200) =~ "Confirming ..."
      assert [] = Contacts.get_project_contacts(project.id)
    end

    test "immediately creates contact when form_params is not recent", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      email = "test@example.com"
      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: email})

      form_params =
        form_params
        |> Ecto.Changeset.change(%{inserted_at: ten_minutes_ago()})
        |> Keila.Repo.update!()

      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        get(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac))

      assert html_response(conn, 200)
      assert [contact = %Contact{email: ^email}] = Contacts.get_project_contacts(project.id)
      assert contact.double_opt_in_at
    end
  end

  describe "POST /double-opt-in" do
    @describetag :double_opt_in
    test "creates Contact from FormParams", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      email = "test@example.com"
      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: email})
      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        post(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac),
          hmac: hmac
        )

      assert html_response(conn, 200)
      assert [contact = %Contact{email: ^email}] = Contacts.get_project_contacts(project.id)
      assert contact.double_opt_in_at
    end

    test "deletes all FormParams with an email address for a form", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      {:ok, form_params1} = Contacts.create_form_params(form.id, %{email: "stewie@example.com"})
      {:ok, form_params2} = Contacts.create_form_params(form.id, %{email: "stewie@example.com"})
      {:ok, form_params3} = Contacts.create_form_params(form.id, %{email: "brian@example.com"})
      hmac = Contacts.double_opt_in_hmac(form.id, form_params2.id)

      conn =
        post(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params2.id, hmac),
          hmac: hmac
        )

      assert html_response(conn, 200)
      assert nil == Repo.reload(form_params1)
      assert nil == Repo.reload(form_params2)
      assert Repo.reload(form_params3)
    end

    test "shows failure page when FormParams were cancelled", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: "stewie@example.com"})
      :ok = Contacts.cancel_form_params(form_params.id)
      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        post(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac),
          hmac: hmac
        )

      assert html_response(conn, 200) =~
               "This confirmation link has expired or has already been used"

      assert [] = Contacts.get_project_contacts(project.id)
    end

    test "also works with custom data fields", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)

      form =
        insert!(:contacts_form,
          project_id: project.id,
          settings: %{captcha_required: false, double_opt_in_required: true},
          field_settings: [
            %{field: :email, cast: true, required: true},
            %{
              field: :data,
              key: "custom",
              cast: true,
              required: true,
              type: :enum,
              allowed_values: [%{label: "Foo", value: "foo"}]
            }
          ]
        )

      email = "test@example.com"
      custom = "foo"

      {:ok, form_params} =
        Contacts.create_form_params(form.id, %{email: email, data: %{"custom" => custom}})

      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        post(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac),
          hmac: hmac
        )

      assert html_response(conn, 200)

      assert [contact = %Contact{email: ^email, data: %{"custom" => ^custom}}] =
               Contacts.get_project_contacts(project.id)

      assert contact.double_opt_in_at
    end

    test "success_url supports Liquid", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id, %{success_url: "https://example.com/{{ contact.id }}"})

      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: "test@example.com"})
      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        post(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac),
          hmac: hmac
        )

      contact = Repo.one(Contact)
      assert redirected_to(conn, 302) == "https://example.com/#{contact.id}"
    end

    test "redirects to verbatim success_url if Liquid is invalid", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)

      form =
        insert_doi_form(project.id, %{success_url: "https://example.com/{{{ invalid_liquid }}"})

      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: "test@example.com"})
      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        post(conn, Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, hmac),
          hmac: hmac
        )

      assert redirected_to(conn, 302) == form.settings.success_url
    end

    @invalid_form_params_id Keila.Contacts.FormParams.Id.encode(0) |> elem(1)
    test "redirects to failure_url when form_params not found", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id, %{failure_url: "https://example.com/failure"})
      hmac = Contacts.double_opt_in_hmac(form.id, @invalid_form_params_id)

      conn =
        get(
          conn,
          Routes.public_form_path(
            conn,
            :double_opt_in,
            form.id,
            @invalid_form_params_id,
            hmac
          )
        )

      assert redirected_to(conn, 302) == form.settings.failure_url
    end

    test "shows failure_text when form_params not found and no failure_url", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id, %{failure_text: "Custom failure message"})
      hmac = Contacts.double_opt_in_hmac(form.id, @invalid_form_params_id)

      conn =
        get(
          conn,
          Routes.public_form_path(
            conn,
            :double_opt_in,
            form.id,
            @invalid_form_params_id,
            hmac
          )
        )

      assert html_response(conn, 200) =~ "Custom failure message"
      assert html_response(conn, 200) =~ "submit the form again"
    end

    test "shows default message when form_params not found and no custom settings", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)
      hmac = Contacts.double_opt_in_hmac(form.id, @invalid_form_params_id)

      conn =
        get(
          conn,
          Routes.public_form_path(
            conn,
            :double_opt_in,
            form.id,
            @invalid_form_params_id,
            hmac
          )
        )

      assert html_response(conn, 200) =~
               "This confirmation link has expired or has already been used"

      assert html_response(conn, 200) =~ "submit the form again"
    end

    test "shows failure message when the HMAC is invalid", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: "test@example.com"})

      conn =
        post(
          conn,
          Routes.public_form_path(conn, :double_opt_in, form.id, form_params.id, "invalid")
        )

      assert html_response(conn, 200) =~
               "This confirmation link has expired or has already been used"
    end
  end

  describe "GET /double-opt-in/cancel" do
    @describetag :double_opt_in
    test "shows confirmation page when form_params is recent", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      email = "test@example.com"
      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: email})
      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        get(
          conn,
          Routes.public_form_path(conn, :cancel_double_opt_in, form.id, form_params.id, hmac)
        )

      assert html_response(conn, 200) =~ "Unsubscribing ..."
      assert Repo.reload(form_params)
    end
  end

  describe "POST /double-opt-in/cancel" do
    @describetag :double_opt_in
    test "marks FormParams as cancelled", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      email = "test@example.com"
      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: email})
      hmac = Contacts.double_opt_in_hmac(form.id, form_params.id)

      conn =
        post(
          conn,
          Routes.public_form_path(conn, :cancel_double_opt_in, form.id, form_params.id, hmac),
          hmac: hmac
        )

      assert html_response(conn, 200) =~ "You will not be subscribed to this list."

      assert [] = Contacts.get_project_contacts(project.id)
      assert Repo.reload(form_params).cancelled_at
    end

    test "shows failure message when the HMAC is invalid", %{conn: conn} do
      {conn, project} = with_login_and_project(conn)
      form = insert_doi_form(project.id)

      {:ok, form_params} = Contacts.create_form_params(form.id, %{email: "test@example.com"})

      conn =
        post(
          conn,
          Routes.public_form_path(
            conn,
            :cancel_double_opt_in,
            form.id,
            form_params.id,
            "invalid"
          )
        )

      assert html_response(conn, 200) =~
               "This confirmation link has expired or has already been used"

      assert Repo.reload(form_params)
    end
  end

  defp insert_doi_form(project_id, settings \\ %{}) do
    insert!(:contacts_form,
      project_id: project_id,
      sender: build(:mailings_sender, project_id: project_id),
      settings: Map.merge(%{captcha_required: false, double_opt_in_required: true}, settings)
    )
  end

  defp now() do
    DateTime.utc_now(:second)
  end

  defp ten_minutes_ago() do
    DateTime.utc_now(:second) |> DateTime.add(-600, :second)
  end
end
