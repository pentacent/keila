defmodule Keila.ContactsTest do
  use Keila.DataCase, async: true
  alias Keila.{Contacts, Contacts.Contact, Projects, Pagination, Tracking}

  setup do
    _root = insert!(:group)
    user = insert!(:user)
    {:ok, project} = Projects.create_project(user.id, params(:project))

    %{project: project}
  end

  @tag :contacts
  test "Create contact", %{project: project} do
    assert {:ok, %Contact{}} = Contacts.create_contact(project.id, params(:contact))
  end

  @tag :contacts
  test "Contact emails are case-insensitive", %{project: project} do
    assert {:ok, contact1} = Contacts.create_contact(project.id, params(:contact))

    assert {:error, _} =
             Contacts.create_contact(
               project.id,
               params(:contact, email: String.upcase(contact1.email))
             )

    assert {:error, _} =
             Contacts.create_contact(
               project.id,
               params(:contact, email: String.downcase(contact1.email))
             )
  end

  @tag :contacts
  test "first_name and last_name are limited to 50 characters", %{project: project} do
    assert {:error, _changeset} =
             Contacts.create_contact(
               project.id,
               params(:contact,
                 first_name: "This is not a real first name it's actually spam!!!"
               )
             )

    assert {:error, _changeset} =
             Contacts.create_contact(
               project.id,
               params(:contact,
                 last_name: "This is not actually a genuine last name it's spam!!!"
               )
             )
  end

  @tag :contacts
  test "Create contact with dynamic cast/validation options from form", %{project: project} do
    params = %{email: email, first_name: _} = build(:contact) |> Map.from_struct()

    form = insert!(:contacts_form, project_id: project.id)
    {:ok, contact} = Contacts.perform_form_action(form, params)
    assert %Contact{email: ^email, first_name: nil, last_name: nil} = contact

    form =
      insert!(:contacts_form,
        project_id: project.id,
        field_settings: [
          %{field: :email, cast: true, required: true},
          %{field: :first_name, cast: true, required: true}
        ]
      )

    params = %{email: email, first_name: first_name} = build(:contact) |> Map.from_struct()

    assert {:error, changeset} =
             Contacts.perform_form_action(form, Map.take(params, [:email]))

    assert [first_name: {_, [validation: :required]}] = changeset.errors

    assert {:ok, contact} = Contacts.perform_form_action(form, params)

    assert %Contact{email: ^email, first_name: ^first_name, last_name: nil} = contact
  end

  @tag :contacts
  test "Edit contact", %{project: project} do
    contact = insert!(:contact, %{project_id: project.id})
    params = params(:contact)
    assert {:ok, updated_contact = %Contact{}} = Contacts.update_contact(contact.id, params)
    assert updated_contact.email == params["email"]
  end

  @tag :contacts
  test "Creating a contact logs a :create event", %{project: project} do
    assert {:ok, contact} = Contacts.create_contact(project.id, params(:contact))
    assert [%{type: :create}] = Tracking.get_contact_events(contact.id)
  end

  @tag :contacts
  test "Updating the status logs a :status_change event with the new status", %{project: project} do
    contact = insert!(:contact, %{project_id: project.id, status: :active})

    assert {:ok, %Contact{status: :unsubscribed}} =
             Contacts.update_contact(contact.id, %{"status" => "unsubscribed"},
               update_status: true
             )

    assert [%{type: :status_change, data: %{"status" => "unsubscribed"}}] =
             Tracking.get_contact_events(contact.id)
  end

  @tag :contacts
  test "Updating a contact without changing the status logs no event", %{project: project} do
    contact = insert!(:contact, %{project_id: project.id, status: :active})

    assert {:ok, _} =
             Contacts.update_contact(contact.id, %{"status" => "active", "first_name" => "Peter"},
               update_status: true
             )

    assert Tracking.get_contact_events(contact.id) == []
  end

  @tag :double_opt_in
  test "Not changing the contact email keeps the double_opt_in_at value", %{project: project} do
    contact =
      insert!(:contact, %{project_id: project.id, double_opt_in_at: DateTime.utc_now(:second)})

    params = params(:contact) |> Map.delete("email")
    assert {:ok, updated_contact = %Contact{}} = Contacts.update_contact(contact.id, params)
    assert updated_contact.first_name == params["first_name"]
    assert updated_contact.double_opt_in_at
  end

  @tag :double_opt_in
  test "Editing an email address removes the double_opt_in_at value", %{project: project} do
    contact =
      insert!(:contact, %{project_id: project.id, double_opt_in_at: DateTime.utc_now(:second)})

    assert contact.double_opt_in_at
    params = params(:contact)
    assert {:ok, updated_contact = %Contact{}} = Contacts.update_contact(contact.id, params)
    assert updated_contact.email == params["email"]
    refute updated_contact.double_opt_in_at
  end

  @tag :contacts
  test "Get project contact by ID, email, and external ID", %{project: project} do
    contact1 = insert!(:contact, %{project_id: project.id})
    contact2 = insert!(:contact, %{project_id: project.id})
    contact3 = insert!(:contact, %{project_id: project.id, external_id: "ext"})

    assert contact1 == Contacts.get_project_contact(contact1.project_id, contact1.id)
    assert contact2 == Contacts.get_project_contact_by_email(contact2.project_id, contact2.email)

    assert contact3 ==
             Contacts.get_project_contact_by_external_id(
               contact3.project_id,
               contact3.external_id
             )
  end

  @tag :contacts
  test "List project contacts", %{project: project} do
    contact1 = insert!(:contact, %{project_id: project.id})
    contact2 = insert!(:contact, %{project_id: project.id})
    _contact3 = insert!(:contact)

    assert contacts = [%Contact{}, %Contact{}] = Contacts.get_project_contacts(project.id)
    assert contact1 in contacts
    assert contact2 in contacts
  end

  @tag :contacts
  test "Query and pagination options are available in get_project_contacts", %{project: project} do
    contact1 = insert!(:contact, %{project_id: project.id, first_name: "A"})
    _contact2 = insert!(:contact, %{project_id: project.id, first_name: "B"})
    _contact3 = insert!(:contact, %{project_id: project.id, first_name: "C"})
    _contact4 = insert!(:contact, %{project_id: project.id, first_name: "D"})
    contact5 = insert!(:contact, %{project_id: project.id, first_name: "E"})
    _contact6 = insert!(:contact)

    opts = [
      paginate: true,
      sort: %{"first_name" => -1},
      filter: %{"$or" => [%{"first_name" => "A"}, %{"first_name" => "E"}]}
    ]

    assert pagination = %Pagination{} = Contacts.get_project_contacts(project.id, opts)
    assert [contact5, contact1] == pagination.data
  end

  @tag :contacts
  test "Pages of get_project_contacts don't overlap when sort values are equal", %{
    project: project
  } do
    inserted_at = ~U[2026-11-16 10:00:00Z]

    contacts =
      insert_n!(:contact, 300, fn n ->
        %{project_id: project.id, inserted_at: DateTime.add(inserted_at, div(n, 20), :second)}
      end)

    paginated_ids =
      for page <- 0..2 do
        Contacts.get_project_contacts(project.id, paginate: [page: page, page_size: 100]).data
      end
      |> List.flatten()
      |> Enum.map(& &1.id)

    assert Enum.sort(paginated_ids) == contacts |> Enum.map(& &1.id) |> Enum.sort()
  end

  @tag :contacts
  test "delete_contact and delete_project_contacts", %{project: project} do
    contact1 = insert!(:contact, %{project_id: project.id})
    _contact2 = insert!(:contact, %{project_id: project.id})
    contact3 = insert!(:contact)

    assert :ok = Contacts.delete_project_contacts(project.id)
    assert nil == Contacts.get_contact(contact1.id)

    assert contact3 == Contacts.get_contact(contact3.id)
    assert :ok = Contacts.delete_contact(contact3.id)
    assert nil == Contacts.get_contact(contact3.id)
  end

  @imported_contacts [
    {"Joël", "Müller-Schultheiß", %{"foo" => "bar"}},
    {"Eliška", "Þorláksson", %{"foo" => [1, 2, 3]}}
  ]

  @tag :contacts
  test "Import RFC 4180 CSV", %{project: project} do
    assert :ok == Contacts.import_csv(project.id, "test/keila/contacts/import_rfc_4180.csv")
    assert_received {:contacts_import_progress, 0, 201}
    assert_received {:contacts_import_progress, 201, 201}

    contacts = Contacts.get_project_contacts(project.id)

    for {first_name, last_name, _data} <- @imported_contacts do
      assert Enum.find(contacts, fn
               %{first_name: ^first_name, last_name: ^last_name} -> true
               _ -> false
             end)
    end
  end

  @tag :contacts
  test "Import RFC 4180 CSV with on_conflict: replace (upsert)", %{project: project} do
    insert!(:contact,
      project_id: project.id,
      email: "joao@example.com",
      first_name: "João",
      last_name: "Milton"
    )

    assert :ok ==
             Contacts.import_csv(project.id, "test/keila/contacts/import_rfc_4180_upsert.csv",
               on_conflict: :replace
             )

    contacts = Contacts.get_project_contacts(project.id)

    expected = [
      %{first_name: "João", last_name: "Nilton"},
      %{first_name: "Elisa", last_name: "Paula"},
      %{first_name: "Foo", last_name: "Bar"}
    ]

    for %{first_name: e_fn, last_name: e_ln} <- expected do
      assert Enum.find(contacts, fn
               %{first_name: ^e_fn, last_name: ^e_ln} -> true
               _ -> false
             end)
    end

    refute Enum.find(contacts, fn
             %{first_name: "João", last_name: "Milton"} -> true
             _ -> false
           end)
  end

  @tag :contacts
  test "Import RFC 4180 CSV with on_conflict: ignore", %{project: project} do
    insert!(:contact,
      project_id: project.id,
      email: "joao@example.com",
      first_name: "João",
      last_name: "Milton"
    )

    assert :ok ==
             Contacts.import_csv(project.id, "test/keila/contacts/import_rfc_4180_upsert.csv",
               on_conflict: :ignore
             )

    contacts = Contacts.get_project_contacts(project.id)

    expected = [
      %{first_name: "João", last_name: "Milton"},
      %{first_name: "Elisa", last_name: "Paula"},
      %{first_name: "Foo", last_name: "Bar"}
    ]

    for %{first_name: e_fn, last_name: e_ln} <- expected do
      assert Enum.find(contacts, fn
               %{first_name: ^e_fn, last_name: ^e_ln} -> true
               _ -> false
             end)
    end

    refute Enum.find(contacts, fn
             %{first_name: "João", last_name: "Nilton"} -> true
             _ -> false
           end)
  end

  @tag :contacts
  test "Import RFC 4180 CSV with data", %{project: project} do
    assert :ok == Contacts.import_csv(project.id, "test/keila/contacts/import_with_data.csv")
    assert_received {:contacts_import_progress, 2, 2}

    contacts = Contacts.get_project_contacts(project.id)

    for {first_name, last_name, data} <- @imported_contacts do
      assert Enum.find(contacts, fn
               %{first_name: ^first_name, last_name: ^last_name, data: ^data} -> true
               _ -> false
             end)
    end
  end

  @tag :contacts
  test "Import RFC 4180 CSV with status column", %{project: project} do
    assert :ok ==
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_rfc_4180_with_status.csv"
             )

    assert_received {:contacts_import_progress, 1, 4}

    assert Repo.get_by(Contacts.Contact, email: "active@example.com")
    refute Repo.get_by(Contacts.Contact, email: "unsubscribed@example.com")
    refute Repo.get_by(Contacts.Contact, email: "unreachable@example.com")
    refute Repo.get_by(Contacts.Contact, email: "empty@example.com")
  end

  @tag :contacts
  test "Import RFC 4180 CSV with external IDs and on_conflict: :ignore", %{project: project} do
    insert!(:contact, project_id: project.id, email: "foo@example.com", external_id: nil)

    assert :ok ==
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_external_ids.csv",
               on_conflict: :ignore
             )

    contacts = Contacts.get_project_contacts(project.id)

    expected = [
      %{email: "foo@example.com", external_id: nil},
      %{email: "foo3@example.com", external_id: "3"}
    ]

    for %{email: email, external_id: external_id} <- expected do
      assert Enum.find(contacts, fn
               %{email: ^email, external_id: ^external_id} -> true
               _ -> false
             end)
    end

    assert length(contacts) == length(expected)
  end

  @tag :contacts
  test "Import CSV with external IDs and on_conflict: :replace", %{project: project} do
    insert!(:contact, project_id: project.id, email: "foo@example.com", external_id: nil)

    assert :ok ==
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_external_ids.csv",
               on_conflict: :replace
             )

    contacts = Contacts.get_project_contacts(project.id)

    expected = [
      %{email: "foo@example.com", external_id: "1"},
      %{email: "foo3@example.com", external_id: "3"}
    ]

    for %{email: email, external_id: external_id} <- expected do
      assert Enum.find(contacts, fn
               %{email: ^email, external_id: ^external_id} -> true
               _ -> false
             end)
    end

    assert length(contacts) == length(expected)
  end

  @tag :contacts
  test "Gracefully handle duplicates with external IDs and on_conflict: :replace", %{
    project: project
  } do
    insert!(:contact, project_id: project.id, email: "foo@example.com", external_id: nil)
    insert!(:contact, project_id: project.id, email: "foo2@example.com", external_id: "1")

    assert {:error, message} =
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_external_ids_duplicate.csv",
               on_conflict: :replace
             )

    assert message =~ "Field email: has already been taken"
  end

  @tag :contacts
  test "Import Excel TSV/CSV", %{project: project} do
    assert :ok == Contacts.import_csv(project.id, "test/keila/contacts/import_excel.csv")
    contacts = Contacts.get_project_contacts(project.id)

    for {first_name, last_name, _data} <- @imported_contacts do
      assert Enum.find(contacts, fn
               %{first_name: ^first_name, last_name: ^last_name} -> true
               _ -> false
             end)
    end
  end

  @tag :contacts
  test "Import LibreOffice CSV", %{project: project} do
    assert :ok == Contacts.import_csv(project.id, "test/keila/contacts/import_libreoffice.csv")
    contacts = Contacts.get_project_contacts(project.id)

    for {first_name, last_name, _data} <- @imported_contacts do
      assert Enum.find(contacts, fn
               %{first_name: ^first_name, last_name: ^last_name} -> true
               _ -> false
             end)
    end
  end

  @tag :contacts
  test "Human-readable CSV error messages", %{project: project} do
    assert {:error, message} =
             Contacts.import_csv(project.id, "test/keila/contacts/import_malformed1.csv")

    assert message =~ "unexpected escape character"

    assert {:error, message} =
             Contacts.import_csv(project.id, "test/keila/contacts/import_malformed2.csv")

    assert message =~ "Field email: can't be blank"
  end

  @tag :contacts
  test "Import updates stored contacts matched by email", %{project: project} do
    contact1 =
      insert!(:contact,
        project_id: project.id,
        email: "Peter@Example.com",
        external_id: nil,
        double_opt_in_at: DateTime.utc_now(:second)
      )

    contact2 =
      insert!(:contact, project_id: project.id, email: "lois@example.com", external_id: nil)

    assert :ok ==
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_without_external_ids.csv"
             )

    assert %{email: "Peter@Example.com", last_name: "Griffin", double_opt_in_at: %DateTime{}} =
             Contacts.get_contact(contact1.id)

    assert %{last_name: "Griffin"} = Contacts.get_contact(contact2.id)
  end

  @tag :contacts
  test "Import fails when an email belongs to a contact with a different external ID",
       %{project: project} do
    insert!(:contact, project_id: project.id, email: "peter@example.com", external_id: "A")

    assert {:error, message} =
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_external_id_mismatch.csv"
             )

    assert message =~ "Field email: has already been taken"
  end

  @tag :double_opt_in
  test "Import removes the double_opt_in_at value when it changes the email",
       %{project: project} do
    contact =
      insert!(:contact,
        project_id: project.id,
        email: "peter@example.com",
        external_id: "B",
        double_opt_in_at: DateTime.utc_now(:second)
      )

    assert :ok ==
             Contacts.import_csv(project.id, "test/keila/contacts/import_email_change.csv")

    assert %{email: "peter.griffin@example.com", double_opt_in_at: nil} =
             Contacts.get_contact(contact.id)
  end

  @tag :contacts
  test "Import moves an email address from one existing contact to another",
       %{project: project} do
    contact1 =
      insert!(:contact, project_id: project.id, email: "peter@example.com", external_id: "1")

    contact2 =
      insert!(:contact, project_id: project.id, email: "lois@example.com", external_id: "2")

    assert :ok == Contacts.import_csv(project.id, "test/keila/contacts/import_email_move.csv")

    assert %{email: "stewie@example.com"} = Contacts.get_contact(contact1.id)
    assert %{email: "peter@example.com"} = Contacts.get_contact(contact2.id)
  end

  @tag :contacts
  test "Import rejects a file with the same email twice", %{project: project} do
    assert {:error, message} =
             Contacts.import_csv(project.id, "test/keila/contacts/import_duplicate_email.csv")

    assert message =~ "line 4"
    assert message =~ "same contact as line 2"
  end

  @tag :contacts
  test "Import rejects a file with two rows matching the same contact", %{project: project} do
    insert!(:contact, project_id: project.id, email: "peter@example.com", external_id: "1")

    assert {:error, message} =
             Contacts.import_csv(project.id, "test/keila/contacts/import_duplicate_contact.csv")

    assert message =~ "line 3"
    assert message =~ "same contact as line 2"
  end

  @tag :contacts
  test "Import reports files that are not UTF-8 encoded with the line", %{project: project} do
    filename = Path.join(System.tmp_dir!(), "import-latin1-#{System.os_time()}.csv")
    File.write!(filename, "Email,First name\nlois@example.com,Lois\nbrian@example.com,Bri\xE4n\n")
    on_exit(fn -> File.rm!(filename) end)

    assert {:error, message} = Contacts.import_csv(project.id, filename)
    assert message =~ "line 3"
    assert message =~ "UTF-8"
  end

  @tag :contacts
  test "Import ignores unknown columns", %{project: project} do
    assert :ok ==
             Contacts.import_csv(project.id, "test/keila/contacts/import_unknown_columns.csv")

    assert [%{email: "lois@example.com", first_name: "Lois", last_name: "Griffin"}] =
             Contacts.get_project_contacts(project.id)
  end

  @tag :contacts
  test "Import reports data over 8 KB with the affected lines", %{project: project} do
    data = Jason.encode!(%{"foo" => String.pad_trailing("", 8_000, "bar")})
    filename = Path.join(System.tmp_dir!(), "import-large-data-#{System.os_time()}.csv")
    rows = [["Email", "Data"], ["stewie@example.com", data]]
    File.write!(filename, NimbleCSV.RFC4180.dump_to_iodata(rows))
    on_exit(fn -> File.rm!(filename) end)

    assert {:error, message} = Contacts.import_csv(project.id, filename)
    assert message =~ "lines 2 to 2"
    assert message =~ "max 8 KB data allowed"
  end

  @tag :contacts
  test "Import with on_conflict: :merge merges data", %{project: project} do
    contact =
      insert!(:contact,
        project_id: project.id,
        email: "peter@example.com",
        first_name: "Peter",
        data: %{"pet" => "Brian", "city" => "Quahog"}
      )

    assert :ok ==
             Contacts.import_csv(project.id, "test/keila/contacts/import_merge.csv",
               on_conflict: :merge
             )

    assert %{
             first_name: "Peter",
             last_name: "Griffin",
             data: %{"pet" => "Brian", "city" => "Providence", "job" => "Brewery"}
           } = Contacts.get_contact(contact.id)
  end

  @tag :contacts
  test "Import with on_conflict: :merge rejects data that is not a JSON object",
       %{project: project} do
    insert!(:contact,
      project_id: project.id,
      email: "peter@example.com",
      data: %{"pet" => "Brian"}
    )

    assert {:error, message} =
             Contacts.import_csv(
               project.id,
               "test/keila/contacts/import_merge_invalid_data.csv",
               on_conflict: :merge
             )

    assert message =~ "Field data: must be a JSON object"
  end

  @tag :contacts
  test "Import with allow_status_changes: true updates the contact status", %{project: project} do
    contact1 = insert!(:contact, project_id: project.id, email: "peter@example.com")

    contact2 =
      insert!(:contact,
        project_id: project.id,
        email: "stewie@example.com",
        status: :unsubscribed
      )

    contact3 =
      insert!(:contact, project_id: project.id, email: "brian@example.com", status: :unreachable)

    assert :ok ==
             Contacts.import_csv(project.id, "test/keila/contacts/import_status_changes.csv",
               allow_status_changes: true
             )

    assert %{status: :unsubscribed} = Contacts.get_contact(contact1.id)
    assert %{status: :unsubscribed} = Contacts.get_contact(contact2.id)
    assert %{status: :active} = Contacts.get_contact(contact3.id)

    assert %{status: :unreachable} =
             Contacts.get_project_contact_by_email(project.id, "lois@example.com")

    assert Enum.any?(
             Tracking.get_contact_events(contact1.id),
             &match?(%{type: :status_change, data: %{"status" => "unsubscribed"}}, &1)
           )
  end

  @tag :contacts
  test "Import with allow_status_changes: true rejects unknown statuses", %{project: project} do
    assert {:error, message} =
             Contacts.import_csv(project.id, "test/keila/contacts/import_status_invalid.csv",
               allow_status_changes: true
             )

    assert message =~ "line 3"
    assert message =~ "Field status: is invalid"
  end

  @tag :contacts
  test "custom data is limited to 8 KB", %{project: project} do
    params = params(:contact)
    data = %{"foo" => String.pad_trailing("", 7_000, "bar")}
    valid_params = Map.put(params, "data", data)
    assert {:ok, _} = Contacts.create_contact(project.id, valid_params)

    params = params(:contact)
    data = %{"foo" => String.pad_trailing("", 9_000, "bar")}
    invalid_params = Map.put(params, "data", data)
    assert {:error, changeset} = Contacts.create_contact(project.id, invalid_params)
    assert %{errors: [data: {"max 8 KB data allowed", _}]} = changeset
  end
end
