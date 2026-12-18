import type { ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderHook, waitFor } from "@testing-library/react";
import { expect, it, vi } from "vitest";
import { useCreatePomodoroMutation } from "../useMutations";
import { uploadPomodoroImage } from "../../lib/storage";
import fixture from "../../../desktop/macos/Tests/Fixtures/pomodoro.json";

const { insert, upload, table, bucket } = vi.hoisted(() => {
  const insert = vi.fn().mockResolvedValue({ error: null, data: null });
  const upload = vi.fn().mockResolvedValue({ error: null, data: null });
  return { insert, upload, table: vi.fn(() => ({ insert })), bucket: vi.fn(() => ({ upload })) };
});
vi.mock("../../lib/supabaseClient", () => ({
  supabase: { from: table, storage: { from: bucket } },
}));

it("keeps web inserts and storage paths compatible with native posts", async () => {
  const client = new QueryClient({ defaultOptions: { mutations: { retry: false } } });
  const { result } = renderHook(useCreatePomodoroMutation, {
    wrapper: ({ children }: { children: ReactNode }) =>
      <QueryClientProvider client={client}>{children}</QueryClientProvider>,
  });
  const clock = vi.spyOn(Date, "now").mockReturnValue(fixture.timestamp);
  try {
    const file = new File(["test"], "image.jpg", { type: "image/jpeg" });
    const { imagePath } = await uploadPomodoroImage(file, fixture.owner);
    expect(bucket).toHaveBeenCalledWith("pomodoro-images");
    expect(upload).toHaveBeenCalledWith(fixture.webPath, file, { contentType: "image/jpeg" });
    expect(imagePath).toBe(fixture.webPath);
    for (const photo of [false, true]) {
      const expected = photo ? fixture.withPhoto : fixture.withoutPhoto;
      const { id, ...common } = expected;
      expect(id).toBe(fixture.id);
      expect(expected.image_url).toBe(photo ? fixture.nativePath : null);
      const payload = {
        user_id: fixture.owner, launch_at: new Date(fixture.timestamp).toISOString(),
        task: fixture.task, completed: true, notes: photo ? fixture.notes : null,
        image_url: photo ? imagePath : null,
      };
      result.current.mutate(payload);
      await waitFor(() => expect(result.current.isSuccess).toBe(true));
      expect(table).toHaveBeenCalledWith("pomodoros");
      expect(insert).toHaveBeenLastCalledWith({ ...common, image_url: payload.image_url });
      expect(insert.mock.lastCall?.[0]).not.toHaveProperty("id");
    }
  } finally {
    clock.mockRestore();
  }
});
